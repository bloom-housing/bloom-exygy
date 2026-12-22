# What goes inside the Grafana workspace: data sources, a folder of dashboards per jurisdiction and
# the global health dashboard. Used by tofu_root_modules/bloomberg_shared.
#
# Kept apart from the workspace itself (modules/central_observability) so the root can leave it out
# (grafana_content_enabled: false): the grafana provider is configured with the workspace's URL and
# a token, which don't exist until the workspace does, so a run that creates or replaces the
# workspace can't also plan these.
#
# The calling root configures the grafana provider.

locals {
  # Matches the datasource UID in the dashboard JSON files. Is just an opaque, auto generated UID.
  prometheus_datasource_uid = "PBFA97CFB590B2093"

  cloudwatch_datasource_uids = { for r in var.cloudwatch_regions : r => "cloudwatch-${r}" }

  dashboard_files = {
    for f in fileset(path.module, "dashboards/*.json") :
    trimsuffix(basename(f), ".json") => jsondecode(file("${path.module}/${f}"))
  }

  # One copy of every dashboard per jurisdiction. The jurisdiction variable becomes a hidden
  # constant so each copy only ever shows its own jurisdiction.
  jurisdiction_dashboards = merge([
    for j, settings in var.jurisdictions : {
      for name, dashboard in local.dashboard_files : "${j}/${name}" => {
        jurisdiction = j
        config = merge(dashboard, {
          # Grafana UIDs are at most 40 characters; jurisdiction names can be longer.
          uid   = substr(sha1("${j}/${name}"), 0, 20)
          title = "${j}: ${dashboard.title}"
          tags  = distinct(concat(try(dashboard.tags, []), ["bloom", j]))
          templating = {
            list = [{
              name    = "jurisdiction"
              type    = "constant"
              hide    = 2
              query   = j
              current = { text = j, value = j }
              options = [{ text = j, value = j, selected = true }]
            }]
          }
        })
      }
    }
  ]...)
}

resource "grafana_data_source" "prometheus" {
  uid        = local.prometheus_datasource_uid
  type       = "prometheus"
  name       = "Prometheus"
  is_default = true
  url        = var.prometheus_endpoint
  # The prometheus API returns a 'Warning: Deprecated authentication method' message for this, but
  # these are the jsonData settings that are used when adding an aws managed prometheus data source
  # through the aws managed grafana UI.
  json_data_encoded = jsonencode({
    httpMethod    = "GET"
    provisionedBy = "aws-datasource-provisioner-app"
    sigV4Auth     = true
    sigV4AuthType = "ec2_iam_role"
    sigV4Region   = var.prometheus_region
  })
}

# CloudWatch metrics are per region, so each region jurisdictions run in gets its own data source.
resource "grafana_data_source" "cloudwatch" {
  for_each = local.cloudwatch_datasource_uids

  uid  = each.value
  type = "cloudwatch"
  name = "CloudWatch ${each.key}"
  json_data_encoded = jsonencode({
    authType      = "ec2_iam_role"
    defaultRegion = each.key
    provisionedBy = "aws-datasource-provisioner-app"
  })
}

resource "grafana_folder" "global" {
  uid   = "bloom-global"
  title = "All jurisdictions"
}

resource "grafana_dashboard" "global_health" {
  folder      = grafana_folder.global.uid
  config_json = jsonencode(local.global_health_dashboard)
}

resource "grafana_folder" "jurisdiction" {
  for_each = var.jurisdictions

  uid   = substr(sha1(each.key), 0, 20)
  title = each.key
}

resource "grafana_dashboard" "jurisdiction" {
  for_each = local.jurisdiction_dashboards

  folder      = grafana_folder.jurisdiction[each.value.jurisdiction].uid
  config_json = jsonencode(each.value.config)
}
