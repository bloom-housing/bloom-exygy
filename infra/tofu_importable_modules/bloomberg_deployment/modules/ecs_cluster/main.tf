# Create an ECS cluster and services for each Bloom binary.
#
# The ECS service-linked role this needs exists once per AWS account, so it is created by the
# account-level root module (tofu_root_modules/bloomberg_shared), not here.
resource "aws_ecs_cluster" "bloom" {
  region = var.aws_region
  name   = var.name_prefix
  setting {
    name  = "containerInsights"
    value = "enhanced"
  }
}

# Set up service discovery for the sites to talk to the api.
resource "aws_service_discovery_http_namespace" "bloom" {
  region      = var.aws_region
  name        = var.name_prefix
  description = "Service namespace the bloom services use."
}

# Create logs groups.
resource "aws_cloudwatch_log_group" "task_logs" {
  for_each = toset(
    concat([ # TODO feed this list in
      "bloom-dbinit",
      "bloom-api",
      "bloom-site-partners",
      "bloom-site-public"
      ], var.bloom_dbseed_image == "" ? [] : ["bloom-dbseed"]
  ))
  region            = var.aws_region
  name              = "${var.name_prefix}-${trimprefix(each.value, "bloom-")}"
  log_group_class   = "STANDARD"
  retention_in_days = var.ecs_logs_retention_days
}

resource "aws_service_discovery_private_dns_namespace" "bloom" {
  region = var.aws_region
  # Jurisdictions in a region share one VPC, which can't have two private DNS zones with one name.
  name        = "${var.name_prefix}.internal"
  description = "Private DNS namespace resolving each bloom task individually."
  vpc         = var.aws_vpc_id
}
