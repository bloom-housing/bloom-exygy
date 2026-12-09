locals {
  aws_account_number = "351280435014"

  spec = yamldecode(file("${path.module}/jurisdiction-spec.yaml"))

  # Must be bloomberg/<jurisdiction_name>/terraform.tfstate, with the jurisdiction_name from
  # jurisdiction-spec.yaml. The plan fails if they differ, so a copied directory can't plan against
  # another client's state.
  tofu_state_key = "bloomberg/${local.spec.jurisdiction_name}/terraform.tfstate"
}

provider "aws" {
  profile = var.aws_profile != "" ? var.aws_profile : null
  region  = try(local.spec.aws_region, "us-west-2")

  # Refuse to touch any other account, whatever credentials are active.
  allowed_account_ids = [local.aws_account_number]

  # Tags every AWS resource in the stack. The stack fails the plan if this is missing (tags.tf).
  default_tags {
    tags = {
      Project      = "bloomberg"
      Jurisdiction = local.spec.jurisdiction_name
      Enviroment   = local.spec.env_type
    }
  }
}

module "client" {
  source = "../../../tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction_spec_sheet"

  spec_sheet_file      = "${path.module}/jurisdiction-spec.yaml"
  clients_dir          = "${path.module}/.."
  shared_settings_file = "${path.module}/../../bloomberg_shared/shared_settings.yaml"

  aws_account_number = local.aws_account_number
  aws_profile        = var.aws_profile
}

output "jurisdiction" {
  value       = module.client.jurisdiction
  description = "Jurisdiction this state file belongs to."

  precondition {
    condition     = local.tofu_state_key == "bloomberg/${local.spec.jurisdiction_name}/terraform.tfstate"
    error_message = "The state file key in versions.tf (${local.tofu_state_key}) doesn't match jurisdiction_name in jurisdiction-spec.yaml (${local.spec.jurisdiction_name}). Fix it before planning: this directory may be pointing at another client's state."
  }
}

output "certificate_status" {
  value       = module.client.certificate_status
  description = "Set certificate_validated: true in the spec sheet once this is ISSUED."
}

output "dns_records" {
  value       = module.client.dns_records
  description = "DNS records this jurisdiction's client must add: certificate validation, the site's domains, and SES DKIM."
}

output "sms_phone_number" {
  value       = module.client.sms_phone_number
  description = "Phone number the Bloom API sends SMS from, if SMS is configured."
}
