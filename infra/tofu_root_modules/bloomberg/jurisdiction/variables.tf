variable "jurisdiction_name" {
  type        = string
  description = "Jurisdiction to deploy. Picks both its spec sheet (s3://<tofu_state_bucket>/bloomberg-config/<name>/jurisdiction-spec.yaml) and its state file (bloomberg/<name>/terraform.tfstate)."
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.jurisdiction_name)) && length(var.jurisdiction_name) <= 17
    error_message = "Must be at most 17 lowercase letters, numbers and dashes, start with a letter, and not end with a dash."
  }
}

variable "aws_account_number" {
  type        = string
  description = "The one AWS account every jurisdiction is deployed into. Kept out of the repository: set TF_VAR_aws_account_number (see ../env.example.sh)."
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_number))
    error_message = "Must be a 12-digit AWS account number."
  }
}

variable "tofu_state_bucket" {
  type        = string
  description = "S3 bucket (us-east-1) holding the state files and, under bloomberg-config/, the spec sheets. Set TF_VAR_tofu_state_bucket (see ../env.example.sh)."
  nullable    = false
}

variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloomberg-production-deployer"
  nullable    = false
}
