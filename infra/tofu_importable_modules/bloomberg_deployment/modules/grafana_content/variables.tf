variable "prometheus_endpoint" {
  type        = string
  description = "Query endpoint of the central Prometheus workspace (its prometheus_endpoint)."
  nullable    = false
}

variable "prometheus_region" {
  type        = string
  description = "Region of the central Prometheus workspace."
  nullable    = false
}

variable "cloudwatch_regions" {
  type        = list(string)
  description = "Every region a jurisdiction runs in. Each gets a CloudWatch data source."
  nullable    = false
}

variable "jurisdictions" {
  type = map(object({
    aws_region = string
    # Whether the jurisdiction's spec sheet has observability_collection_enabled. Only then does
    # the global dashboard show its Prometheus stats.
    metrics_enabled = bool
  }))
  description = "Every jurisdiction, keyed by jurisdiction_name. Each gets a Grafana folder of dashboards and a row on the global health dashboard."
  nullable    = false

  validation {
    condition     = alltrue([for j in values(var.jurisdictions) : contains(var.cloudwatch_regions, j.aws_region)])
    error_message = "Every jurisdiction's aws_region must be in cloudwatch_regions."
  }
}
