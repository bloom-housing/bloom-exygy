# Every jurisdiction runs in one VPC shared across the account, created by
# tofu_root_modules/bloomberg_shared (modules/vpc). This stack only looks it up and adds this
# jurisdiction's own security groups, which are what isolate it from the other jurisdictions.
#
# bloomberg_shared creates one shared VPC per region that any spec sheet uses. A jurisdiction in a
# new region needs bloomberg_shared applied first.
#
# A root module that creates its own VPC instead (tofu_root_modules/bloom_prodlike) passes it in as
# var.network, and nothing is looked up.
locals {
  aws_privatelink_services = ["secretsmanager", "rds", "data-servicediscovery", "aps-workspaces"]

  lookup_network = var.network == null

  aws_vpc_id             = local.lookup_network ? one(data.aws_vpcs.shared[0].ids) : var.network.vpc_id
  aws_private_subnet_ids = local.lookup_network ? sort(data.aws_subnets.private[0].ids) : var.network.private_subnet_ids
  aws_public_subnet_ids  = local.lookup_network ? sort(data.aws_subnets.public[0].ids) : var.network.public_subnet_ids
  aws_privatelink_security_group_ids = local.lookup_network ? {
    for svc, sg in data.aws_security_group.privatelink : svc => sg.id
  } : var.network.privatelink_security_group_ids
  aws_security_groups = module.security_groups.aws_security_groups
}

# aws_vpcs (not aws_vpc) so that a missing network gets a clear error instead of "no matching VPC".
data "aws_vpcs" "shared" {
  count = local.lookup_network ? 1 : 0

  region = var.aws_region
  tags = {
    Name         = var.shared_network_name
    Jurisdiction = "_shared"
  }

  lifecycle {
    postcondition {
      condition     = length(self.ids) == 1
      error_message = "Expected exactly one shared VPC named ${var.shared_network_name} in ${var.aws_region}, found ${length(self.ids)}. Apply tofu_root_modules/bloomberg_shared first: it creates a shared VPC in every region a spec sheet uses."
    }
  }
}

data "aws_subnets" "private" {
  count = local.lookup_network ? 1 : 0

  region = var.aws_region
  filter {
    name   = "vpc-id"
    values = [local.aws_vpc_id]
  }
  tags = {
    Tier = "private"
  }

  lifecycle {
    postcondition {
      # RDS subnet groups and load balancers need at least two availability zones.
      condition     = length(self.ids) >= 2
      error_message = "The shared VPC ${var.shared_network_name} has fewer than two private subnets. Apply tofu_root_modules/bloomberg_shared first."
    }
  }
}

data "aws_subnets" "public" {
  count = local.lookup_network ? 1 : 0

  region = var.aws_region
  filter {
    name   = "vpc-id"
    values = [local.aws_vpc_id]
  }
  tags = {
    Tier = "public"
  }

  lifecycle {
    postcondition {
      condition     = length(self.ids) >= 2
      error_message = "The shared VPC ${var.shared_network_name} has fewer than two public subnets. Apply tofu_root_modules/bloomberg_shared first."
    }
  }
}

data "aws_security_group" "privatelink" {
  for_each = toset(local.lookup_network ? local.aws_privatelink_services : [])
  region   = var.aws_region
  vpc_id   = local.aws_vpc_id
  name     = "${var.shared_network_name}-${each.key}-privatelink-endpoint"
}

module "security_groups" {
  source      = "../../modules/security_groups"
  name_prefix = local.name_prefix

  aws_region         = var.aws_region
  aws_vpc_id         = local.aws_vpc_id
  bloom_dbseed_image = local.bloom_dbseed_image

  aws_privatelink_security_group_ids = local.aws_privatelink_security_group_ids

  vpc_peering_settings = var.vpc_peering_settings
}
