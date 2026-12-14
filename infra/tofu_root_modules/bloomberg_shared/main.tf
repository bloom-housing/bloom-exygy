# Account-level resources for the multi-jurisdiction Bloom deployment.
#
# Every jurisdiction (tofu_root_modules/bloomberg/jurisdiction) is deployed into the same AWS
# account. Resources that can only exist once per account, or once per region, live here, in their
# own state file, so no single jurisdiction's state owns them and destroying a jurisdiction can't
# remove them.
#
# Apply this before the first jurisdiction, and again whenever a spec sheet adds a jurisdiction in
# a region no other jurisdiction uses yet.
#
# Grafana's data sources and dashboards are only managed while grafana_content_enabled is true in
# the shared settings. The grafana provider is configured from the Grafana workspace created here,
# so a run that creates or replaces that workspace can't also plan its contents. Create or replace
# the workspace with grafana_content_enabled: false, then set it true and apply again.
terraform {
  required_version = ">= 1.8"

  required_providers {
    aws = {
      version = "6.21.0"
      source  = "hashicorp/aws"
    }
    external = {
      version = "2.4.2"
      source  = "hashicorp/external"
    }
    grafana = {
      version = "4.28.2"
      source  = "hashicorp/grafana"
    }
  }

  # Jurisdiction names must start with a letter, so "_shared" can never collide with one.
  backend "s3" {
    profile      = var.aws_profile != "" ? var.aws_profile : null
    region       = local.tofu_state_bucket_region
    bucket       = var.tofu_state_bucket
    key          = "${local.tofu_state_key_prefix}/_shared/state"
    use_lockfile = true
  }
}

variable "aws_account_number" {
  type        = string
  description = "The one AWS account every jurisdiction is deployed into. Kept out of the repository: set TF_VAR_aws_account_number (see ../bloomberg/env.example.sh)."
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_number))
    error_message = "Must be a 12-digit AWS account number."
  }
}

variable "tofu_state_bucket" {
  type        = string
  description = "S3 bucket (us-east-1) holding the state files and, under bloomberg-config/, the spec sheets and shared settings. Set TF_VAR_tofu_state_bucket (see ../bloomberg/env.example.sh)."
  nullable    = false
}

variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloomberg-production-deployer"
  nullable    = false
}

locals {
  aws_account_number = var.aws_account_number
  default_aws_region = "us-east-1"

  tofu_state_bucket_region = "us-east-1"
  tofu_state_key_prefix    = "bloomberg"

  # Every region a jurisdiction is deployed to gets its own shared network and SES identities.
  # Read from every jurisdiction's spec sheet in S3 (modules/spec_sheet_store), keyed by
  # jurisdiction_name.
  specs = module.config.specs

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
  # tofu_root_modules/bloomberg/jurisdiction, which lets each jurisdiction's API send from them.
  shared_settings       = module.config.shared_settings
  shared_ses_identities = try(local.shared_settings.ses_identities, [])

  # The VPC every jurisdiction in a region runs in. The jurisdiction stacks look it up by this name
  # (shared_network_name in the jurisdiction stack), so keep the two in sync.
  shared_network_name = "bloom-shared"

  grafana_editor_group_ids = try(local.shared_settings.grafana_editor_group_ids, [])

  # The one Prometheus workspace and Grafana every jurisdiction's metrics go to. Its region is in
  # the shared settings, which the jurisdiction stacks read too. They find the workspace by this
  # alias (the stack's observability_workspace_alias), so keep that in sync.
  observability_region = try(local.shared_settings.observability_region, local.default_aws_region)
  observability_name   = "bloom-shared"

  grafana_content_enabled   = try(local.shared_settings.grafana_content_enabled, false) == true
  grafana_token_age_seconds = 3 * 60
  aws_cli_profile           = var.aws_profile != "" ? "--profile ${var.aws_profile}" : ""

  # Existing VPCs to peer with, keyed by region and then a short name, e.g.
  #   "us-west-2" = { legacy-db = { aws_account_number = 123456789012, vpc_id = "vpc-...", allowed_cidr_range = "172.31.0.0/16" } }
  # The peer must be in the same region. A jurisdiction then opts its database in with
  # vpc_peering_settings in its spec sheet.
  vpc_peerings = {}
}

# Reads the configuration from S3. Pinned to the bucket's region.
provider "aws" {
  alias               = "config"
  profile             = var.aws_profile != "" ? var.aws_profile : null
  region              = local.tofu_state_bucket_region
  allowed_account_ids = [local.aws_account_number]
}

# The spec sheets and shared settings, kept out of this repository; see ../bloomberg/README.md.
module "config" {
  source    = "../../tofu_importable_modules/bloomberg_deployment/modules/spec_sheet_store"
  providers = { aws = aws.config }

  bucket = var.tofu_state_bucket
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

# The Prometheus and Grafana workspaces.
module "observability" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/central_observability"

  aws_account_number = local.aws_account_number
  aws_region         = local.observability_region
  name_prefix        = local.observability_name

  cloudwatch_regions       = sort(tolist(local.regions))
  grafana_editor_group_ids = local.grafana_editor_group_ids
}

# Create a grafana service account and short-lived service account token to use for the grafana
# provider. We need to use a data source here because we need the token to be recreated before the
# plan phase. Otherwise, the plan phase would fail because the expired token would be used to
# refresh the data for the grafana resources.
data "external" "grafana_token" {
  count = local.grafana_content_enabled ? 1 : 0

  program = [
    "/usr/bin/env",
    "bash",
    "-c",
    <<-EOT
      set -eu
      if ! type -P aws &>/dev/null; then
        echo 'ERROR: aws required' >&2
        exit 1
      fi

      echo 'Checking if grafana service account exists...' >&2
      sa_id="$(
        aws grafana list-workspace-service-accounts \
          ${local.aws_cli_profile} \
          --region ${local.observability_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --no-paginate \
          --query 'serviceAccounts[0].id' \
          --output text
      )"
      if [ "$sa_id" = 'None' ]; then
        echo 'Service account not found, creating...' >&2
        sa_id="$(
          aws grafana create-workspace-service-account \
            ${local.aws_cli_profile} \
            --region ${local.observability_region} \
            --workspace-id ${module.observability.grafana_workspace_id} \
            --name terraform \
            --grafana-role ADMIN \
            --query 'id' \
            --output text
        )"
      fi

      echo 'Checking if old service account token exists...' >&2
      token_id="$(
        aws grafana list-workspace-service-account-tokens \
          ${local.aws_cli_profile} \
          --region ${local.observability_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --service-account-id "$sa_id" \
          --no-paginate \
          --query 'serviceAccountTokens[0].id' \
          --output text
      )"
      if [ "$token_id" != 'None' ]; then
        echo 'Token exists, deleting...' >&2
        aws grafana delete-workspace-service-account-token \
          ${local.aws_cli_profile} \
          --region ${local.observability_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --service-account-id "$sa_id" \
          --token-id "$token_id" >/dev/null
      fi

      echo 'Creating short-lived service account token...' >&2
      token="$(
        aws grafana create-workspace-service-account-token \
          ${local.aws_cli_profile} \
          --region ${local.observability_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --service-account-id "$sa_id" \
          --name terraform \
          --seconds-to-live ${local.grafana_token_age_seconds} \
          --query 'serviceAccountToken.key' \
          --output text
      )"
      if [ "$token" = '' ]; then
        echo 'ERROR: got back empty string for token.' >&2
        exit 1
      fi

      echo "{\"key\": \"$token\"}"
    EOT
  ]
}

# Unused while grafana_content_enabled is false: nothing then uses this provider.
provider "grafana" {
  url  = local.grafana_content_enabled ? module.observability.grafana_url : "https://localhost"
  auth = local.grafana_content_enabled ? data.external.grafana_token[0].result.key : "unused"
}

# Grafana's data sources, a folder of dashboards per jurisdiction, and the All jurisdictions health
# dashboard.
module "grafana" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/grafana_content"
  count  = local.grafana_content_enabled ? 1 : 0

  prometheus_endpoint = module.observability.prometheus_endpoint
  prometheus_region   = local.observability_region
  cloudwatch_regions  = sort(tolist(local.regions))
  jurisdictions = {
    for j, spec in local.specs : j => {
      aws_region      = local.jurisdiction_regions[j]
      metrics_enabled = try(spec.observability_collection_enabled, false) == true
    }
  }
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
    error_message = "The same SES identity is created more than once in a region (spec sheets' ses_identities and the shared settings): ${jsonencode(module.spec_sheet_checks.duplicate_ses_identities)}"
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

output "grafana_url" {
  value       = module.observability.grafana_url
  description = "Grafana with a folder of dashboards per jurisdiction and the All jurisdictions health dashboard."
}

output "ses_details" {
  value       = module.ses
  description = "Details for the shared SES identities in each region, including DNS records to add for verification."
}
