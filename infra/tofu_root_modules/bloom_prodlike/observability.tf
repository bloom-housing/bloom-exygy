# This environment's own Prometheus and Grafana workspaces, and what goes inside Grafana. The same
# modules, and the same two-step creation, as bloomberg_shared.

module "observability" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/central_observability"

  aws_account_number = local.aws_account_number
  aws_region         = local.aws_region
  name_prefix        = local.name_prefix

  cloudwatch_regions = [local.aws_region]
  grafana_editor_group_ids = [
    "b4680488-f001-70d7-ffc0-306719591374" # bloom-prodlike-deployers
  ]
}

locals {
  aws_cli_profile           = var.aws_profile != "" ? "--profile ${var.aws_profile}" : ""
  grafana_token_age_seconds = 3 * 60
}

# Create a grafana service account and short-lived service account token to use for the grafana
# provider. We need to use a data source here because we need the token to be recreated before the
# plan phase. Otherwise, the plan phase would fail because the expired token would be used to
# refresh the data for the grafana resources.
data "external" "grafana_token" {
  count = local.grafana_content_enabled ? 1 : 0

  program = [
    "/usr/bin/env",
    "bash",
    "-c",
    <<-EOT
      set -eu
      if ! type -P aws &>/dev/null; then
        echo 'ERROR: aws required' >&2
        exit 1
      fi

      echo 'Checking if grafana service account exists...' >&2
      sa_id="$(
        aws grafana list-workspace-service-accounts \
          ${local.aws_cli_profile} \
          --region ${local.aws_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --no-paginate \
          --query 'serviceAccounts[0].id' \
          --output text
      )"
      if [ "$sa_id" = 'None' ]; then
        echo 'Service account not found, creating...' >&2
        sa_id="$(
          aws grafana create-workspace-service-account \
            ${local.aws_cli_profile} \
            --region ${local.aws_region} \
            --workspace-id ${module.observability.grafana_workspace_id} \
            --name terraform \
            --grafana-role ADMIN \
            --query 'id' \
            --output text
        )"
      fi

      echo 'Checking if old service account token exists...' >&2
      token_id="$(
        aws grafana list-workspace-service-account-tokens \
          ${local.aws_cli_profile} \
          --region ${local.aws_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --service-account-id "$sa_id" \
          --no-paginate \
          --query 'serviceAccountTokens[0].id' \
          --output text
      )"
      if [ "$token_id" != 'None' ]; then
        echo 'Token exists, deleting...' >&2
        aws grafana delete-workspace-service-account-token \
          ${local.aws_cli_profile} \
          --region ${local.aws_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --service-account-id "$sa_id" \
          --token-id "$token_id" >/dev/null
      fi

      echo 'Creating short-lived service account token...' >&2
      token="$(
        aws grafana create-workspace-service-account-token \
          ${local.aws_cli_profile} \
          --region ${local.aws_region} \
          --workspace-id ${module.observability.grafana_workspace_id} \
          --service-account-id "$sa_id" \
          --name terraform \
          --seconds-to-live ${local.grafana_token_age_seconds} \
          --query 'serviceAccountToken.key' \
          --output text
      )"
      if [ "$token" = '' ]; then
        echo 'ERROR: got back empty string for token.' >&2
        exit 1
      fi

      echo "{\"key\": \"$token\"}"
    EOT
  ]
}

# Unused while grafana_content_enabled is false: nothing then uses this provider.
provider "grafana" {
  url  = local.grafana_content_enabled ? module.observability.grafana_url : "https://localhost"
  auth = local.grafana_content_enabled ? data.external.grafana_token[0].result.key : "unused"
}

# Grafana's data sources and dashboards.
module "grafana" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/grafana_content"
  count  = local.grafana_content_enabled ? 1 : 0

  prometheus_endpoint = module.observability.prometheus_endpoint
  prometheus_region   = local.aws_region
  cloudwatch_regions  = [local.aws_region]
  jurisdictions = {
    (local.name) = {
      aws_region      = local.aws_region
      metrics_enabled = var.observability_collection_enabled
    }
  }
}
