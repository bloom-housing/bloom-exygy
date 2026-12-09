variable "aws_account_number" {
  type        = string
  description = "AWS account number that is being configured."
}

variable "aws_region" {
  type        = string
  description = "Region the Prometheus and Grafana workspaces are in. Jurisdictions in other regions write to it across regions."
}

variable "name_prefix" {
  type        = string
  description = "Name of the Prometheus workspace (its alias) and the Grafana workspace. The jurisdiction stack finds the workspace by this alias (its observability_workspace_alias), so keep the two in sync."
  nullable    = false
}

variable "cloudwatch_regions" {
  type        = list(string)
  description = "Every region a jurisdiction runs in. Grafana's role may read CloudWatch in each."
  nullable    = false
}

variable "grafana_editor_group_ids" {
  type        = list(string)
  description = "IAM Identity Center group IDs that get the editor role on the Grafana workspace."
  default     = []
  nullable    = false
}
