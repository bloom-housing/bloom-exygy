# Deploys one jurisdiction, chosen by var.jurisdiction_name, into its own state file. Every
# jurisdiction's configuration lives in S3, not in this repository; see ../README.md.

# Reads the configuration. Pinned to the bucket's region, since the default provider's region comes
# from the spec sheet this reads.
provider "aws" {
  alias               = "config"
  profile             = var.aws_profile != "" ? var.aws_profile : null
  region              = "us-east-1"
  allowed_account_ids = [var.aws_account_number]
}

module "config" {
  source    = "../../../tofu_importable_modules/bloomberg_deployment/modules/spec_sheet_store"
  providers = { aws = aws.config }

  bucket            = var.tofu_state_bucket
  jurisdiction_name = var.jurisdiction_name
}

locals {
  spec = module.config.spec
}

provider "aws" {
  profile = var.aws_profile != "" ? var.aws_profile : null
  region  = try(local.spec.aws_region, "us-west-2")

  # Refuse to touch any other account, whatever credentials are active.
  allowed_account_ids = [var.aws_account_number]

  # Tags every AWS resource in the stack. The stack fails the plan if this is missing (tags.tf).
  default_tags {
    tags = {
      Project      = "bloomberg"
      Jurisdiction = var.jurisdiction_name
      Enviroment   = try(local.spec.env_type, "")
    }
  }
}

# module "client" {
#   source = "../../../tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction_spec_sheet"

#   spec            = local.spec
#   all_specs       = module.config.specs
#   shared_settings = module.config.shared_settings

#   aws_account_number = var.aws_account_number
#   aws_profile        = var.aws_profile
# }

# output "jurisdiction" {
#   value       = module.client.jurisdiction
#   description = "Jurisdiction this state file belongs to."
# }

# output "certificate_status" {
#   value       = module.client.certificate_status
#   description = "Set certificate_validated: true in the spec sheet once this is ISSUED."
# }

# output "dns_records" {
#   value       = module.client.dns_records
#   description = "DNS records this jurisdiction's client must add: certificate validation, the site's domains, and SES DKIM."
# }

# output "sms_phone_number" {
#   value       = module.client.sms_phone_number
#   description = "Phone number the Bloom API sends SMS from, if SMS is configured."
# }

# output "admin_password_secret_arn" {
#   value       = module.client.admin_password_secret_arn
#   description = "Secrets Manager secret holding the initial password of the admin dbseed creates (DBSEED_ADMIN_EMAIL), or null. Read it with: aws secretsmanager get-secret-value --secret-id <arn> --query SecretString --output text"
# }
