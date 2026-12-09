variable "spec_sheet_file" {
  type        = string
  description = "Path to this client's jurisdiction-spec.yaml."
  nullable    = false
}

variable "clients_dir" {
  type        = string
  description = "Directory holding every client's directory (tofu_root_modules/bloomberg). Their spec sheets are read only for the uniqueness checks."
  nullable    = false
}

variable "shared_settings_file" {
  type        = string
  description = "Path to tofu_root_modules/bloomberg_shared/shared_settings.yaml."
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
