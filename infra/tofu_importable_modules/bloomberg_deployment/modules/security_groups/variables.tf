variable "aws_region" {
  type        = string
  description = "Region to deploy AWS resources to"
}

variable "name_prefix" {
  type        = string
  description = "Prefix for the names of the resources in this module, unique per jurisdiction (e.g. bloom-alameda). Several jurisdictions share one VPC, and security group names must be unique within a VPC."
  nullable    = false
}

variable "aws_vpc_id" {
  type        = string
  description = "ID of the shared Bloom VPC (created by tofu_root_modules/bloomberg_shared)."
  nullable    = false
}

variable "aws_privatelink_security_group_ids" {
  type        = map(string)
  description = "Security group of each shared PrivateLink endpoint, keyed by AWS service name (secretsmanager, rds, data-servicediscovery, aps-workspaces)."
  nullable    = false

  validation {
    condition = alltrue([
      for svc in ["secretsmanager", "rds", "data-servicediscovery", "aps-workspaces"] :
      contains(keys(var.aws_privatelink_security_group_ids), svc)
    ])
    error_message = "Must have a security group for each of secretsmanager, rds, data-servicediscovery and aps-workspaces."
  }
}

variable "bloom_dbseed_image" {
  type        = string
  description = "Container image for the Bloom dbseed process. Leave empty to disable running the dbseed process."
  default     = ""
}

variable "vpc_peering_settings" {
  type = object({
    aws_account_number        = number
    allowed_security_group_id = string
  })
  description = "If not null, processes in allowed_security_group_id in a peered VPC are allowed to send traffic to this jurisdiction's database. The peering connection itself is set up in tofu_root_modules/bloomberg_shared (vpc_peerings)."
  default     = null
}
