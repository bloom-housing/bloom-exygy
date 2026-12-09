output "otel_sidecar_containers" {
  value       = local.otel_sidecar_containers
  description = "Collector sidecar container definitions to add to each service's task, keyed api, site-partners and site-public. Empty lists when collection is disabled."
}

output "otel_env_vars" {
  value       = local.otel_env_vars
  description = "Environment variables pointing a service's OpenTelemetry SDK at its sidecar, or turning the SDK off."
}
