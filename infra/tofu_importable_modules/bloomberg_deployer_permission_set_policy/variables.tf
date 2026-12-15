variable "iam_identity_center_instance_arn" {
  type        = string
  description = "ARN of the IAM Identity Center Instance where the bloom deployer permission set exists."
}

variable "permission_set_arn" {
  type        = string
  description = "ARN of the bloom deployer permission set to configure."
}

variable "bloom_deployment_aws_account_number" {
  type        = string
  description = "AWS account number of the bloom deployment account this permission set manages."
}

variable "bloom_deployment_aws_region" {
  type        = string
  description = "AWS region the bloom deployment will be deployed to."
}

variable "bloom_deployment_aws_regions" {
  type        = list(string)
  description = "Additional AWS regions the deployer may deploy to, besides bloom_deployment_aws_region, e.g. every region a multi-jurisdiction deployment's spec sheets use."
  default     = []
  nullable    = false
}

variable "bloom_deployment_tofu_state_bucket_name" {
  type        = string
  description = "S3 bucket name that will store the OpenTofu state for the bloom deployment this permission set manages."
}

variable "bloom_deployment_tofu_state_file_prefix" {
  type        = string
  description = "Object name prefix for the OpenTofu state files for the bloom deployment this permission set manages."
}

variable "additional_tofu_state_key_prefixes" {
  type        = list(string)
  description = "Extra object key prefixes in the state bucket the deployer may read and write every state file under, e.g. [\"bloomberg\"] for the per-jurisdiction state at bloomberg/<jurisdiction>/terraform.tfstate."
  default     = []
  nullable    = false
}

variable "read_only_config_key_prefixes" {
  type        = list(string)
  description = "Object key prefixes in the state bucket the deployer may only read, e.g. [\"bloomberg-config\"] for the jurisdictions' spec sheets. Must not overlap additional_tofu_state_key_prefixes."
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for p in var.read_only_config_key_prefixes : !contains(var.additional_tofu_state_key_prefixes, p)
    ])
    error_message = "A prefix can't be both read-only configuration and read-write state."
  }
}

variable "managed_policy_name_prefix" {
  type        = string
  default     = "bloom-deployer"
  description = "Prefix for the customer managed policy names created in the bloom deployment account"
}