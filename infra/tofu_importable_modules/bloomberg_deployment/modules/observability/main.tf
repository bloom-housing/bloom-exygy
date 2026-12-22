# The OpenTelemetry collector sidecars for one jurisdiction's services. The metrics go to the
# central Prometheus workspace in tofu_root_modules/bloomberg_shared (modules/central_observability),
# which also holds Grafana and every jurisdiction's dashboards.
#
# The collector's config files are in infra/aws_otel_collector. They label every series with
# jurisdiction=BLOOM_JURISDICTION, which is how the shared dashboards tell jurisdictions apart.

locals {
  otel_env_vars = var.observability_collection_enabled ? {
    OTEL_EXPORTER_OTLP_ENDPOINT = "http://127.0.0.1:4317"
    } : {
    OTEL_SDK_DISABLED = "true" // needed or the app will keep trying to export and spam logs with errors
  }

  # The API's collector also scrapes Prisma's metrics; the sites' only receives OTLP.
  collector_configs = {
    api             = "/etc/api-ecs-sidecar-config.yaml"
    "site-partners" = "/etc/sites-ecs-sidecar-config.yaml"
    "site-public"   = "/etc/sites-ecs-sidecar-config.yaml"
  }

  otel_sidecar_containers = {
    for svc, config in local.collector_configs : svc => var.observability_collection_enabled ? [
      {
        name      = "otel-sidecar"
        image     = var.bloom_otel_collector_image
        essential = false
        command   = ["--config", config]
        environment = [
          { name = "PROMETHEUS_REMOTE_WRITE_ENDPOINT", value = var.prometheus_remote_write_endpoint },
          { name = "PROMETHEUS_REGION", value = var.prometheus_region },
          { name = "BLOOM_JURISDICTION", value = var.jurisdiction_name },
        ]
        portMappings = [
          {
            containerPort = 4317
            appProtocol   = "grpc"
          }
        ]
        restartPolicy = {
          enabled = true
        }
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            "awslogs-region"        = var.aws_region
            "awslogs-group"         = var.aws_cloudwatch_log_group_names[svc]
            "awslogs-stream-prefix" = "otel-sidecar"
          }
        }
      }
    ] : []
  }
}
