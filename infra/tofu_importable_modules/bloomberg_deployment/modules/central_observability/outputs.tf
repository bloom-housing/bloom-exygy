output "grafana_url" {
  value       = "https://${aws_grafana_workspace.bloom.endpoint}"
  description = "URL of the Grafana workspace."
}

output "grafana_workspace_id" {
  value       = aws_grafana_workspace.bloom.id
  description = "ID of the Grafana workspace, used to get a token for the grafana provider."
}

output "aws_prometheus_workspace_arn" {
  value = aws_prometheus_workspace.bloom.arn
}

output "prometheus_endpoint" {
  value       = aws_prometheus_workspace.bloom.prometheus_endpoint
  description = "Query endpoint of the Prometheus workspace, for Grafana's data source."
}

output "prometheus_remote_write_endpoint" {
  value       = "${aws_prometheus_workspace.bloom.prometheus_endpoint}api/v1/remote_write"
  description = "Where every jurisdiction's collector sidecar sends metrics."
}
