variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use. Set to \"\" in CI so the OIDC env-var credentials are used."
  default     = "bloom-dev-deployer"
}

variable "git_sha" {
  type        = string
  description = "This is the git_sha of the bloom core commit that is to be deployed"
  default     = "1949f9141f8bc79bcee11b79a7850b22d0493ad1"
}

variable "observability_collection_enabled" {
  type        = bool
  description = "Toggle flag to turn on/off the metrics collector for the environment"
  default     = "false"
}
