variable "aws_region" { # TODO move validations into top level module
  type        = string
  description = "Region to deploy AWS resources to"
  validation {
    condition = (
      var.aws_region == "us-east-1" ||
      var.aws_region == "us-east-2" ||
      var.aws_region == "us-west-1" ||
      var.aws_region == "us-west-2"
    )
    error_message = "Must be 'us-east-1', 'us-east-2', 'us-west-1', or 'us-west-2'."
  }
}

variable "bloom_api_container_iam_role_arn" {
  type        = string
  description = "AWS arn for the bloom api IAM role"
}

variable "domain_name" {
  type        = string
  description = "Domain name the bloom deployment will be served on"
}

variable "is_prod" {
  type        = bool
  description = "Whether the of environment this deployment is going in is production or not"
  default     = false
}

variable "name_prefix" {
  type        = string
  description = "Prefix for the names of the resources in this module, unique per jurisdiction (e.g. bloom-alameda). Several jurisdictions share one AWS account, so names must not collide."
  nullable    = false
}
