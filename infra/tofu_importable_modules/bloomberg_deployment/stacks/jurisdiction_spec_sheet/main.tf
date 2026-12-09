# Deploys one jurisdiction from its spec sheet. Called by each client's root module in
# tofu_root_modules/bloomberg/<client>/, which only adds its own backend (its own state file) and
# the AWS provider.
#
# Reads every other client's spec sheet too, but only to check that host names, SES identities and
# jurisdiction names are unique across the account. It never deploys anything for them.

locals {
  default_aws_region = "us-west-2"

  spec = yamldecode(file(var.spec_sheet_file))

  # Every client's spec sheet, grouped by jurisdiction_name so a name used twice is caught below
  # rather than failing with a duplicate key error.
  spec_files = fileset(var.clients_dir, "*/jurisdiction-spec.yaml")
  specs_by_name = {
    for f in local.spec_files :
    yamldecode(file("${var.clients_dir}/${f}")).jurisdiction_name => {
      dir  = dirname(f)
      spec = yamldecode(file("${var.clients_dir}/${f}"))
    }...
  }
  duplicate_names = { for name, entries in local.specs_by_name : name => [for e in entries : e.dir] if length(entries) > 1 }
  specs           = { for name, entries in local.specs_by_name : name => entries[0].spec }

  shared_settings = yamldecode(file(var.shared_settings_file))

  # SES identities bloomberg_shared creates in every region; the API may send from them too.
  shared_ses_identities = try(local.shared_settings.ses_identities, [])
}

# Host names and SES identities must be unique across the account. This plan only fails on
# conflicts this jurisdiction is part of, so one bad spec sheet doesn't block the others
# (bloomberg_shared fails on all of them).
module "spec_sheet_checks" {
  source = "../../modules/spec_sheet_checks"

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
    for h, owners in module.spec_sheet_checks.duplicate_hostnames : h => owners if contains(owners, local.spec.jurisdiction_name)
  }
  my_duplicate_ses_identities = {
    for k, owners in module.spec_sheet_checks.duplicate_ses_identities : k => owners if contains(owners, local.spec.jurisdiction_name)
  }
}

module "jurisdiction" {
  source = "../jurisdiction"

  jurisdiction_name = local.spec.jurisdiction_name
  env_type          = local.spec.env_type

  domain_name           = local.spec.domain_name
  certificate_validated = try(local.spec.certificate_validated, null)

  aws_account_number = var.aws_account_number
  aws_profile        = var.aws_profile
  aws_region         = try(local.spec.aws_region, local.default_aws_region)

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
  observability_collection_enabled = try(local.spec.observability_collection_enabled, null)
  # Where bloomberg_shared put the central Prometheus workspace. Null keeps the stack's default.
  observability_region = try(local.shared_settings.observability_region, null)
}
