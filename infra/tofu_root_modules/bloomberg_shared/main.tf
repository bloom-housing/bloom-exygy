# Account-level resources for the multi-jurisdiction Bloom deployment.
#
# Every jurisdiction (tofu_root_modules/bloomberg) is deployed into the same AWS account. Resources
# that can only exist once per account, or once per region, live here, in their own state file, so
# no single jurisdiction's state owns them and destroying a jurisdiction can't remove them.
#
# Apply this before the first jurisdiction, and again whenever a spec sheet adds a jurisdiction in
# a region no other jurisdiction uses yet.
terraform {
  required_version = ">= 1.8"

  required_providers {
    aws = {
      version = "6.21.0"
      source  = "hashicorp/aws"
    }
  }

  # Jurisdiction names must start with a letter, so "_shared" can never collide with one.
  backend "s3" {
    profile      = var.aws_profile != "" ? var.aws_profile : null
    region       = local.tofu_state_bucket_region
    bucket       = local.tofu_state_bucket_name
    key          = "${local.tofu_state_key_prefix}/_shared/terraform.tfstate"
    use_lockfile = true
  }
}

variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloom-dev-deployer"
  nullable    = false
}

locals {
  # Keep in sync with tofu_root_modules/bloomberg/main.tf.
  aws_account_number = "242477209009"
  default_aws_region = "us-west-2"

  tofu_state_bucket_region = "us-east-1"
  tofu_state_bucket_name   = "bloom-core-tofu-state-files"
  tofu_state_key_prefix    = "bloomberg"

  # Every region a jurisdiction is deployed to gets its own shared network and SES identities.
  # Read from the same spec sheets the bloomberg root deploys.
  # TODO read the spec sheets from S3 once tofu_root_modules/bloomberg does.
  specs = {
    for f in fileset("${path.module}/../clients", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${path.module}/../clients/${f}"))
  }
  jurisdiction_regions = {
    for j, spec in local.specs : j => try(spec.aws_region, local.default_aws_region)
  }
  regions = toset(values(local.jurisdiction_regions))

  # Fixed address range for each region's shared VPC. Set once per region and never change it
  # (that would replace the VPC and everything in it). The ranges don't overlap, so the regions can
  # later be peered or joined by a transit gateway. Covers every region the jurisdiction stack
  # accepts (its aws_region validation); add an entry here when adding a region there.
  vpc_cidr_ranges = {
    "us-west-2" = "10.0.0.0/16"
    "us-east-1" = "10.1.0.0/16"
    "us-east-2" = "10.2.0.0/16"
    "us-west-1" = "10.3.0.0/16"
  }

  # Create a CloudTrail data store so that audit events are query-able in SQL. The old
  # single-deployment stack only created this in production accounts. It records every region.
  audit_data_store_enabled = false

  # SES identities used by more than one jurisdiction, created in every region in use. Shared with
  # tofu_root_modules/bloomberg_dev, which lets each jurisdiction's API send from them.
  shared_settings       = yamldecode(file("${path.module}/shared_settings.yaml"))
  shared_ses_identities = try(local.shared_settings.ses_identities, [])

  # The VPC every jurisdiction in a region runs in. The jurisdiction stacks look it up by this name
  # (shared_network_name in the jurisdiction stack), so keep the two in sync.
  shared_network_name = "bloom-shared"

  # Existing VPCs to peer with, keyed by region and then a short name, e.g.
  #   "us-west-2" = { legacy-db = { aws_account_number = 123456789012, vpc_id = "vpc-...", allowed_cidr_range = "172.31.0.0/16" } }
  # The peer must be in the same region. A jurisdiction then opts its database in with
  # vpc_peering_settings in its spec sheet.
  vpc_peerings = {}
}

provider "aws" {
  profile             = var.aws_profile != "" ? var.aws_profile : null
  region              = local.default_aws_region
  allowed_account_ids = [local.aws_account_number]

  default_tags {
    tags = {
      Jurisdiction = "_shared"
    }
  }
}

# ECS needs this to run tasks. An account has only one (IAM is global), and every jurisdiction's
# cluster in every region uses it.
resource "aws_iam_service_linked_role" "ecs" {
  aws_service_name = "ecs.amazonaws.com"
}

resource "aws_cloudtrail_event_data_store" "audit" {
  count = local.audit_data_store_enabled ? 1 : 0

  region                         = local.default_aws_region
  name                           = "audit"
  multi_region_enabled           = true
  retention_period               = 30
  termination_protection_enabled = true
}

module "ses" {
  source   = "../../tofu_importable_modules/bloomberg_deployment/modules/ses"
  for_each = local.regions

  aws_region     = each.key
  ses_identities = local.shared_ses_identities
}

# One VPC per region: subnets, NAT gateways and PrivateLink endpoints are paid for once per region
# rather than once per jurisdiction. Each jurisdiction adds its own security groups to the VPC in
# its region (modules/security_groups).
module "vpc" {
  source   = "../../tofu_importable_modules/bloomberg_deployment/modules/vpc"
  for_each = local.regions

  name_prefix = local.shared_network_name

  aws_region     = each.key
  vpc_cidr_range = local.vpc_cidr_ranges[each.key]
  vpc_peerings   = lookup(local.vpc_peerings, each.key, {})
}

# Host names and SES identities must be unique across the account. Each jurisdiction's own plan
# only fails on conflicts it is part of; this fails on any of them.
module "spec_sheet_checks" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/spec_sheet_checks"

  jurisdictions = {
    for j, spec in local.specs : j => {
      aws_region     = local.jurisdiction_regions[j]
      domain_name    = try(spec.domain_name, "")
      ses_identities = try(spec.ses_identities, [])
    }
  }
  shared_ses_identities = local.shared_ses_identities
}

output "jurisdiction_regions" {
  value       = local.jurisdiction_regions
  description = "The region each jurisdiction's spec sheet deploys it to."

  precondition {
    condition     = length(module.spec_sheet_checks.duplicate_hostnames) == 0
    error_message = "More than one jurisdiction uses the same host name (domain_name or partners.<domain_name>): ${jsonencode(module.spec_sheet_checks.duplicate_hostnames)}"
  }
  precondition {
    condition     = length(module.spec_sheet_checks.duplicate_ses_identities) == 0
    error_message = "The same SES identity is created more than once in a region (spec sheets' ses_identities and shared_settings.yaml): ${jsonencode(module.spec_sheet_checks.duplicate_ses_identities)}"
  }
}

output "networks" {
  value = {
    for region, vpc in module.vpc : region => {
      vpc_id                 = vpc.aws_vpc_id
      cidr_range             = local.vpc_cidr_ranges[region]
      private_subnet_ids     = vpc.aws_private_subnet_ids
      public_subnet_ids      = vpc.aws_public_subnet_ids
      nat_gateway_public_ips = vpc.aws_nat_gateway_public_ips
    }
  }
  description = "The shared VPC in each region. Outbound internet traffic from every jurisdiction in a region comes from that region's nat_gateway_public_ips."
}

output "ses_details" {
  value       = module.ses
  description = "Details for the shared SES identities in each region, including DNS records to add for verification."
}
