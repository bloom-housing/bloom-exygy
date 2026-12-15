variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloom-dev-deployer"
}

variable "git_sha" {
  type        = string
  description = "This is the git_sha of the bloom core commit that is to be deployed"
  default     = "3de29045580ba129a7cee4030085e64edaa539de"
}

variable "observability_collection_enabled" {
  type        = bool
  description = "Toggle flag to turn on/off the metrics collector for the environment"
  default     = "false"
}
