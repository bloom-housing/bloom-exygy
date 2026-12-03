variable "jurisdiction" {
  type        = string
  description = "Jurisdiction to plan or apply. Must match a spec sheet at ../clients/<jurisdiction>.yaml whose jurisdiction_name is the same value. Also selects the state file, so it must be set for `tofu init` too (run.sh does this via TF_VAR_jurisdiction)."
  nullable    = false

  validation {
    condition     = try(yamldecode(file("${path.module}/../clients/${var.jurisdiction}.yaml")).jurisdiction_name == var.jurisdiction, false)
    error_message = "No spec sheet for this jurisdiction: ../clients/<jurisdiction>.yaml must exist and its jurisdiction_name must equal the jurisdiction variable."
  }
}

variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloom-dev-deployer"
  nullable    = false
}
