variable "aws_profile" {
  type        = string
  description = "AWS CLI profile to use when running aws commands in local-exec provisioners."
  default     = ""
}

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

variable "aws_db_address" {
  type        = string
  description = "Address of the database"
}

variable "aws_db_instance_id" {
  type        = string
  description = "ID of the AWS RDS instance"
}

variable "aws_ecs_cluster_arn" {
  type        = string
  description = "ECS Cluster Arn"
}

variable "aws_iam_role_bloom_ecs_arn" {
  type        = string
  description = "IAM Role for the Bloom ECS Cluster" # TODO is this right?
}

variable "aws_iam_role_bloom_container_arn" {
  type        = string
  description = "IAM Role for the Bloom API Container."
}

variable "aws_cloudwatch_log_group_name" {
  type        = string
  description = "CloudWatch log group the service writes to."
}

variable "aws_private_subnet_ids" {
  type        = set(string)
  description = "A set of subnet IDs to use with the ALB"
}

variable "aws_security_group_id" {
  type        = string
  description = "Security Group ID"
}

variable "domain_name" {
  type        = string
  description = "Domain name the bloom deployment will be served on"
}

variable "bloom_dbseed_run_number" {
  type        = number
  description = "The run number is used to trigger additional runs of the dbinit process. The dbinit process will not be re-triggered unless the run number is changed."
  default     = 1
}

variable "bloom_dbseed_image" {
  type        = string
  description = "Container image for the Bloom dbinit process."
}

variable "bloom_dbseed_env_vars" {
  type        = map(any)
  description = "Environment variables for the Bloom DBSeed tasks. This is merged with the default env vars set in the main.tf file, with these variables taking precedence."
  default     = {}
}

variable "name_prefix" {
  type        = string
  description = "Prefix for the names of the resources in this module, unique per jurisdiction (e.g. bloom-alameda). Several jurisdictions share one AWS account, so names must not collide."
  nullable    = false
}

variable "jurisdiction_name" {
  type        = string
  description = "Name of the jurisdiction for DBSeed task"
}

variable "is_prod" {
  type        = bool
  description = "Whether the of environment this deployment is going in is production or not"
  default     = false
}

variable "secretsmanager_admin_password_arn" {
  type        = string
  description = "ARN of the Secrets Manager secret passed to dbseed as DBSEED_ADMIN_PASSWORD, or null for none."
  default     = null
}
