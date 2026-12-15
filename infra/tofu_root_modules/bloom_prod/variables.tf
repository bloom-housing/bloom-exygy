variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloom-prod-deployer"
}

variable "git_sha" {
  type        = string
  description = "This is the git_sha of the bloom core commit that is to be deployed"

  validation {
    condition     = can(regex("^[0-9a-f]{40}$", var.git_sha))
    error_message = "git_sha must be a full 40-character lowercase hex git SHA."
  }
}

variable "observability_collection_enabled" {
  type        = bool
  description = "Toggle flag to turn on/off the metrics collector for the environment"
  default     = "false"
}
