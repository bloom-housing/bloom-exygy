locals {
  # Every jurisdiction is deployed into this one AWS account.
  aws_account_number = "242477209009"
  default_aws_region = "us-west-2"
  aws_profile        = var.aws_profile

  tofu_state_bucket_region = "us-east-1"
  tofu_state_bucket_name   = "bloom-core-tofu-state-files"
  tofu_state_key_prefix    = "bloomberg"

  # TODO: read the spec sheets from the YAML file in S3 instead of the local clients/ directory.
  spec = yamldecode(file("${path.module}/../clients/${var.jurisdiction}.yaml"))

  aws_region = try(local.spec.aws_region, local.default_aws_region)
}

provider "aws" {
  profile = local.aws_profile != "" ? local.aws_profile : null
  region  = local.aws_region

  # Refuse to touch any other account, whatever credentials are active.
  allowed_account_ids = [local.aws_account_number]

  # Tags every AWS resource in the stack. The stack fails the plan if this is missing (tags.tf).
  default_tags {
    tags = {
      Jurisdiction = var.jurisdiction
    }
  }
}

module "jurisdiction" {
  source = "../../tofu_importable_modules/bloom_deployment/stacks/jurisdiction"

  jurisdiction_name = var.jurisdiction
  env_type          = local.spec.env_type

  domain_name         = local.spec.domain_name
  aws_certificate_arn = local.spec.aws_certificate_arn

  aws_account_number = local.aws_account_number
  aws_profile        = local.aws_profile
  aws_region         = local.aws_region

  base_deployment_image = local.spec.base_deployment_image
  bloom_services_config = try(local.spec.bloom_services_config, null)

  # Optional settings: a key missing from the spec sheet passes null, which falls back to the
  # stack's default.
  google_translate_settings        = try(local.spec.google_translate_settings, null)
  ecs_logs_retention_days          = try(local.spec.ecs_logs_retention_days, null)
  database_config                  = try(local.spec.database_config, null)
  ses_identities                   = try(local.spec.ses_identities, null)
  bloom_api_sms_config             = try(local.spec.bloom_api_sms_config, null)
  vpc_peering_settings             = try(local.spec.vpc_peering_settings, null)
  grafana_editor_group_ids         = try(local.spec.grafana_editor_group_ids, null)
  observability_collection_enabled = try(local.spec.observability_collection_enabled, null)
}

output "jurisdiction" {
  value       = var.jurisdiction
  description = "Jurisdiction this state file belongs to."
}
