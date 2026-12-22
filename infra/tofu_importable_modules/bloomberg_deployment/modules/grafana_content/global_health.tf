# The "All jurisdictions" dashboard: one row of health stats per jurisdiction.
#
# Running task counts and database CPU come from CloudWatch, so they show a problem even when a
# jurisdiction has stopped sending metrics altogether (a stopped service sends nothing to
# Prometheus, which would otherwise just look empty). The Prometheus stats are only added for
# jurisdictions with metrics collection turned on.

locals {
  ecs_services = {
    "API"           = "bloom-api"
    "Partners site" = "bloom-site-partners"
    "Public site"   = "bloom-site-public"
  }

  # Grafana lays panels out on a 24-column grid.
  stat_width  = 4
  stat_height = 4
  row_height  = 1 + local.stat_height

  prometheus_datasource = { type = "prometheus", uid = local.prometheus_datasource_uid }

  # Colors a stat red below n and green at or above it.
  at_least = {
    for n in [1, 3] : n => {
      mode  = "absolute"
      steps = [{ color = "red", value = null }, { color = "green", value = n }]
    }
  }

  stat_options = {
    reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false }
    colorMode     = "background"
    graphMode     = "none"
    justifyMode   = "center"
    textMode      = "value"
  }

  jurisdiction_panels = [
    for i, j in sort(keys(var.jurisdictions)) : concat(
      [{
        type      = "row"
        title     = "${j} (${var.jurisdictions[j].aws_region})"
        collapsed = false
        gridPos   = { x = 0, y = i * local.row_height, w = 24, h = 1 }
        panels    = []
      }],

      # Tasks ECS is actually running for each service. 0 means the service is down. The sites
      # don't exist until the jurisdiction's certificate is validated.
      [
        for k, name in keys(local.ecs_services) : {
          type        = "stat"
          title       = "${name} tasks"
          description = "ECS tasks running for ${local.ecs_services[name]} (Container Insights)."
          datasource  = { type = "cloudwatch", uid = local.cloudwatch_datasource_uids[var.jurisdictions[j].aws_region] }
          gridPos     = { x = k * local.stat_width, y = i * local.row_height + 1, w = local.stat_width, h = local.stat_height }
          fieldConfig = { defaults = { thresholds = local.at_least[1], noValue = "0", unit = "none" }, overrides = [] }
          options     = local.stat_options
          targets = [{
            refId            = "A"
            datasource       = { type = "cloudwatch", uid = local.cloudwatch_datasource_uids[var.jurisdictions[j].aws_region] }
            queryMode        = "Metrics"
            metricQueryType  = 0
            metricEditorMode = 0
            region           = "default"
            namespace        = "ECS/ContainerInsights"
            metricName       = "RunningTaskCount"
            dimensions       = { ClusterName = "bloom-${j}", ServiceName = local.ecs_services[name] }
            matchExact       = true
            statistic        = "Minimum"
            period           = "60"
          }]
        }
      ],

      [{
        type        = "stat"
        title       = "Database CPU"
        description = "CPU use of the RDS instance bloom-${j}."
        datasource  = { type = "cloudwatch", uid = local.cloudwatch_datasource_uids[var.jurisdictions[j].aws_region] }
        gridPos     = { x = 3 * local.stat_width, y = i * local.row_height + 1, w = local.stat_width, h = local.stat_height }
        fieldConfig = {
          defaults = {
            unit = "percent"
            thresholds = {
              mode  = "absolute"
              steps = [{ color = "green", value = null }, { color = "orange", value = 70 }, { color = "red", value = 90 }]
            }
          }
          overrides = []
        }
        options = local.stat_options
        targets = [{
          refId            = "A"
          datasource       = { type = "cloudwatch", uid = local.cloudwatch_datasource_uids[var.jurisdictions[j].aws_region] }
          queryMode        = "Metrics"
          metricQueryType  = 0
          metricEditorMode = 0
          region           = "default"
          namespace        = "AWS/RDS"
          metricName       = "CPUUtilization"
          dimensions       = { DBInstanceIdentifier = "bloom-${j}" }
          matchExact       = true
          statistic        = "Average"
          period           = "300"
        }]
      }],

      # A conditional (? :) can't return two differently shaped lists, so filter instead.
      [for p in [
        {
          type        = "stat"
          title       = "Services sending metrics"
          description = "How many of the API, partners site and public site sent metrics in the last 5 minutes."
          datasource  = local.prometheus_datasource
          gridPos     = { x = 4 * local.stat_width, y = i * local.row_height + 1, w = local.stat_width, h = local.stat_height }
          fieldConfig = { defaults = { thresholds = local.at_least[3], noValue = "0", unit = "none" }, overrides = [] }
          options     = local.stat_options
          targets = [{
            refId      = "A"
            datasource = local.prometheus_datasource
            expr       = "count(count by (job) (last_over_time({jurisdiction=\"${j}\", job=~\"bloom-api|bloom-site-partners|bloom-site-public\"}[5m]))) or vector(0)"
            instant    = true
          }]
        },
        {
          type        = "stat"
          title       = "API 5xx (15m)"
          description = "Server errors the API returned in the last 15 minutes."
          datasource  = local.prometheus_datasource
          gridPos     = { x = 5 * local.stat_width, y = i * local.row_height + 1, w = local.stat_width, h = local.stat_height }
          fieldConfig = {
            defaults = {
              unit     = "none"
              decimals = 0
              thresholds = {
                mode  = "absolute"
                steps = [{ color = "green", value = null }, { color = "red", value = 1 }]
              }
            }
            overrides = []
          }
          options = local.stat_options
          targets = [{
            refId      = "A"
            datasource = local.prometheus_datasource
            expr       = "sum(increase(metrics_interceptor_request_counter_total{job=\"bloom-api\", jurisdiction=\"${j}\", response_code=~\"5..\"}[15m])) or vector(0)"
            instant    = true
          }]
        },
      ] : p if var.jurisdictions[j].metrics_enabled],
    )
  ]

  global_health_dashboard = {
    uid           = "bloom-global-health"
    title         = "All jurisdictions: health"
    tags          = ["bloom"]
    editable      = true
    schemaVersion = 39
    refresh       = "1m"
    time          = { from = "now-1h", to = "now" }
    timezone      = "browser"
    templating    = { list = [] }
    annotations   = { list = [] }
    panels        = flatten(local.jurisdiction_panels)
  }
}
