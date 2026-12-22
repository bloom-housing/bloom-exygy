variable "bucket" {
  type        = string
  description = "S3 bucket holding the configuration (the tofu state bucket)."
  nullable    = false
}

variable "prefix" {
  type        = string
  description = "Key prefix of the configuration, without a trailing slash. Must not hold any state files."
  default     = "bloomberg-config"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9_-]*$", var.prefix))
    error_message = "Must be a single path segment: lowercase letters, numbers, dashes and underscores."
  }
}

variable "jurisdiction_name" {
  type        = string
  description = "If set, the spec output is this jurisdiction's spec sheet, and the plan fails if it has none."
  default     = null
}
