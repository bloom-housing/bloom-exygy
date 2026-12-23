# Metrics from every jurisdiction go to one Prometheus workspace, created with Grafana and every
# jurisdiction's dashboards by tofu_root_modules/bloomberg_shared. This stack only adds the
# collector sidecars that send to it, so it looks the workspace up by its alias.
#
# A root module that creates its own workspace instead (tofu_root_modules/bloom_prodlike) passes it
# in as var.prometheus_workspace, and nothing is looked up.
locals {
  lookup_prometheus = var.observability_collection_enabled && var.prometheus_workspace == null

  prometheus = !var.observability_collection_enabled ? null : {
    arn              = local.lookup_prometheus ? data.aws_prometheus_workspace.central[0].arn : var.prometheus_workspace.arn
    remote_write_url = "${local.lookup_prometheus ? data.aws_prometheus_workspace.central[0].prometheus_endpoint : var.prometheus_workspace.endpoint}api/v1/remote_write"
    region           = var.observability_region
  }
}

data "aws_prometheus_workspaces" "central" {
  count = local.lookup_prometheus ? 1 : 0

  region       = var.observability_region
  alias_prefix = var.observability_workspace_alias

  lifecycle {
    postcondition {
      condition     = length([for a in self.aliases : a if a == var.observability_workspace_alias]) == 1
      error_message = "No Prometheus workspace with alias ${var.observability_workspace_alias} in ${var.observability_region}. Apply tofu_root_modules/bloomberg_shared first, or turn off observability_collection_enabled."
    }
  }
}

data "aws_prometheus_workspace" "central" {
  count = local.lookup_prometheus ? 1 : 0

  region = var.observability_region
  workspace_id = one([
    for i, a in data.aws_prometheus_workspaces.central[0].aliases :
    data.aws_prometheus_workspaces.central[0].workspace_ids[i] if a == var.observability_workspace_alias
  ])
}

module "observability" {
  source = "../../modules/observability"

  aws_region        = var.aws_region
  jurisdiction_name = var.jurisdiction_name

  aws_cloudwatch_log_group_names = {
    for svc in ["api", "site-partners", "site-public"] :
    svc => module.ecs_cluster.aws_task_log_group_names["bloom-${svc}"]
  }

  bloom_otel_collector_image = local.images.bloom_otel_collector

  observability_collection_enabled = var.observability_collection_enabled
  prometheus_remote_write_endpoint = try(local.prometheus.remote_write_url, null)
  prometheus_region                = try(local.prometheus.region, null)
}
