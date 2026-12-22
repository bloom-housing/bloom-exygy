# The one place every jurisdiction's metrics go, and the one Grafana that shows them. Used by
# tofu_root_modules/bloomberg_shared, not by the jurisdiction stack.
#
# Each jurisdiction's OpenTelemetry collector sidecar writes to the Prometheus workspace here,
# labeling every series with jurisdiction="<jurisdiction_name>" (see infra/aws_otel_collector).
#
# Only the AWS resources are here. What goes inside Grafana (data sources and dashboards) is in
# modules/grafana_content, which bloomberg_shared adds only while grafana_content_enabled is true,
# because the grafana provider can't be configured until this workspace exists.

resource "aws_prometheus_workspace" "bloom" {
  region = var.aws_region
  alias  = var.name_prefix
}

resource "aws_grafana_workspace" "bloom" {
  region                   = var.aws_region
  name                     = var.name_prefix
  description              = "Dashboards for every Bloom jurisdiction."
  account_access_type      = "CURRENT_ACCOUNT"
  authentication_providers = ["AWS_SSO"]
  permission_type          = "SERVICE_MANAGED"
  data_sources             = ["PROMETHEUS", "CLOUDWATCH"]
  role_arn                 = aws_iam_role.bloom_grafana.arn
}

resource "aws_grafana_role_association" "bloom" {
  count = length(var.grafana_editor_group_ids) == 0 ? 0 : 1

  region       = var.aws_region
  workspace_id = aws_grafana_workspace.bloom.id
  role         = "EDITOR"
  group_ids    = var.grafana_editor_group_ids
}
