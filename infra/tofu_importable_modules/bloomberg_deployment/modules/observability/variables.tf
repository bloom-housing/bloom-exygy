variable "aws_region" {
  type        = string
  description = "Region the jurisdiction's services run in."
}

variable "aws_cloudwatch_log_group_names" {
  type        = map(string)
  description = "Log group for each service's sidecar, keyed api, site-partners and site-public."

  validation {
    condition     = alltrue([for k in ["api", "site-partners", "site-public"] : contains(keys(var.aws_cloudwatch_log_group_names), k)])
    error_message = "Must have the keys api, site-partners and site-public."
  }
}

variable "bloom_otel_collector_image" {
  type        = string
  description = "Container image for the AWS Distro for OpenTelemetry collector sidecar (built from infra/aws_otel_collector)."
}

variable "jurisdiction_name" {
  type        = string
  description = "Value of the jurisdiction label on every metric this jurisdiction sends."
  nullable    = false
}

variable "observability_collection_enabled" {
  type     = bool
  default  = false
  nullable = false
}

variable "prometheus_remote_write_endpoint" {
  type        = string
  description = "Remote write URL of the central Prometheus workspace. Null when collection is disabled."
  default     = null

  validation {
    condition     = !var.observability_collection_enabled || var.prometheus_remote_write_endpoint != null
    error_message = "Required when observability_collection_enabled is true."
  }
}

variable "prometheus_region" {
  type        = string
  description = "Region of the central Prometheus workspace."
  default     = null
}
