variable "spec" {
  type        = any
  description = "This jurisdiction's decoded jurisdiction-spec.yaml."
  nullable    = false
}

variable "all_specs" {
  type        = any
  description = "Every jurisdiction's decoded spec sheet, keyed by jurisdiction_name, this one included. Only used for the uniqueness checks."
  nullable    = false
}

variable "shared_settings" {
  type        = any
  description = "The decoded shared_settings.yaml (bloomberg_shared)."
  nullable    = false
}

variable "aws_account_number" {
  type        = string
  description = "The one AWS account every jurisdiction is deployed into."
  nullable    = false
}

variable "aws_profile" {
  type        = string
  description = "AWS CLI profile for the aws commands some modules run. \"\" uses the environment's credentials (CI)."
  default     = ""
  nullable    = false
}
