variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloom-prod-deployer"
  nullable    = false
}

# No default: an apply that forgot it would otherwise roll the site back to an old release.
variable "git_sha" {
  type        = string
  description = "git SHA of the Bloom images to deploy. To keep the deployed release, pass the deployed_git_sha output."
  nullable    = false

  validation {
    condition     = can(regex("^[0-9a-f]{40}$", var.git_sha))
    error_message = "git_sha must be a full 40-character lowercase hex git SHA."
  }
}

variable "observability_collection_enabled" {
  type        = bool
  description = "Run the metrics collector sidecars next to the API and sites."
  default     = false
  nullable    = false
}
