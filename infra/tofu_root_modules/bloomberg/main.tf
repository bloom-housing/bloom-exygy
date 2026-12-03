locals {
  # Every jurisdiction is deployed into this one AWS account.
  aws_account_number = "242477209009"
  default_aws_region = "us-west-2"
  aws_profile        = var.aws_profile

  tofu_state_bucket_region = "us-east-1"
  tofu_state_bucket_name   = "bloom-core-tofu-state-files"
  tofu_state_key_prefix    = "bloomberg"

  # TODO: read the spec sheets from the YAML file in S3 instead of the local clients/ directory.
  specs = {
    for f in fileset("${path.module}/../clients", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${path.module}/../clients/${f}"))
  }
  spec = local.specs[var.jurisdiction]

  aws_region = try(local.spec.aws_region, local.default_aws_region)

  # SES identities bloomberg_shared creates in every region; the API may send from them too.
  shared_ses_identities = try(yamldecode(file("${path.module}/../bloomberg_shared/shared_settings.yaml")).ses_identities, [])
}

# Host names and SES identities must be unique across the account. This plan only fails on
# conflicts this jurisdiction is part of, so one bad spec sheet doesn't block the others
# (bloomberg_shared fails on all of them).
module "spec_sheet_checks" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/spec_sheet_checks"

  jurisdictions = {
    for j, spec in local.specs : j => {
      aws_region     = try(spec.aws_region, local.default_aws_region)
      domain_name    = try(spec.domain_name, "")
      ses_identities = try(spec.ses_identities, [])
    }
  }
  shared_ses_identities = local.shared_ses_identities
}

locals {
  my_duplicate_hostnames = {
    for h, owners in module.spec_sheet_checks.duplicate_hostnames : h => owners if contains(owners, var.jurisdiction)
  }
  my_duplicate_ses_identities = {
    for k, owners in module.spec_sheet_checks.duplicate_ses_identities : k => owners if contains(owners, var.jurisdiction)
  }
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
  source = "../../tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction"

  jurisdiction_name = var.jurisdiction
  env_type          = local.spec.env_type

  domain_name           = local.spec.domain_name
  certificate_validated = try(local.spec.certificate_validated, null)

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
  shared_ses_identities            = local.shared_ses_identities
  bloom_api_sms_config             = try(local.spec.bloom_api_sms_config, null)
  vpc_peering_settings             = try(local.spec.vpc_peering_settings, null)
  grafana_editor_group_ids         = try(local.spec.grafana_editor_group_ids, null)
  observability_collection_enabled = try(local.spec.observability_collection_enabled, null)
}

output "jurisdiction" {
  value       = var.jurisdiction
  description = "Jurisdiction this state file belongs to."

  precondition {
    condition     = length(local.my_duplicate_hostnames) == 0
    error_message = "Another jurisdiction's spec sheet uses the same host name (domain_name or partners.<domain_name>): ${jsonencode(local.my_duplicate_hostnames)}"
  }
  precondition {
    condition     = length(local.my_duplicate_ses_identities) == 0
    error_message = "This jurisdiction's ses_identities are also created by another spec sheet, or by bloomberg_shared (shared_settings.yaml), in the same region: ${jsonencode(local.my_duplicate_ses_identities)}"
  }
}

output "certificate_status" {
  value       = module.jurisdiction.certificate_status
  description = "Set certificate_validated: true in the spec sheet once this is ISSUED."
}

output "dns_records" {
  value       = module.jurisdiction.dns_records
  description = "DNS records this jurisdiction's client must add: certificate validation, the site's domains, and SES DKIM."
}

output "sms_phone_number" {
  value       = module.jurisdiction.sms_phone_number
  description = "Phone number the Bloom API sends SMS from, if SMS is configured."
}
