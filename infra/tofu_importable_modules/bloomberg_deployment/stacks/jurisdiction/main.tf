locals {
  is_prod                 = var.env_type == "production"
  ecs_logs_retention_days = var.ecs_logs_retention_days != null ? var.ecs_logs_retention_days : (local.is_prod ? 30 : 3)

  services = var.bloom_services_config

  # Every Bloom image defaults to <registry>/<name>:gitsha-<base_deployment_image>; a non-empty
  # image_override in bloom_services_config replaces it. The collector isn't a Bloom image: it's
  # built from this repository's infra/aws_otel_collector (otel_collector_image).
  default_images = merge(
    {
      for svc, name in {
        bloom_api           = "api"
        bloom_partners_site = "partners"
        bloom_public_site   = "public"
        bloom_dbinit        = "dbinit"
        bloom_dbseed        = "dbseed"
      } : svc => "${var.image_registry}/${name}:gitsha-${var.base_deployment_image}"
    },
    { bloom_otel_collector = var.otel_collector_image },
  )

  images = {
    for svc, image in local.default_images :
    svc => local.services[svc].image_override != "" ? local.services[svc].image_override : image
  }

  # dbseed must create the jurisdiction under the same name the public site looks up, and with the
  # languages the site offers, so both default to the public site's settings. Any DBSEED_* var set
  # in bloom_dbseed.env_vars wins.
  public_site_env = local.services.bloom_public_site.env_vars
  dbseed_env_vars = merge(
    { DBSEED_JURISDICTION_NAME = local.public_site_env["JURISDICTION_NAME"] },
    contains(keys(local.public_site_env), "LANGUAGES") ? { DBSEED_LANGUAGES = local.public_site_env["LANGUAGES"] } : {},
    local.services.bloom_dbseed.env_vars,
  )

  # A generated password for the admin dbseed creates, when the spec names one.
  create_admin_password = local.services.bloom_dbseed.enabled && contains(keys(local.services.bloom_dbseed.env_vars), "DBSEED_ADMIN_EMAIL")

  # The modules below treat an empty dbseed image as "don't run dbseed".
  bloom_dbseed_image = local.services.bloom_dbseed.enabled ? local.images.bloom_dbseed : ""

  # Every jurisdiction shares one AWS account, so every resource name starts with this. Keeping
  # the "bloom-" prefix lets the deployer IAM policy scope permissions with bloom-* patterns.
  name_prefix = "bloom-${var.jurisdiction_name}"
}

# Account-wide resources (the CloudTrail audit data store, the ECS service-linked role, shared SES
# identities) live in tofu_root_modules/bloomberg_shared, not in this per-jurisdiction stack.

# The load balancer, and the two websites behind it, wait for the certificate: its HTTPS listener
# can't be created until the client has added the validation DNS records (see certificate.tf).
module "alb" {
  count       = var.certificate_validated ? 1 : 0
  source      = "../../modules/alb"
  name_prefix = local.name_prefix

  aws_certificate_arn    = aws_acm_certificate.bloom.arn
  aws_certificate_status = aws_acm_certificate.bloom.status
  aws_vpc_id             = local.aws_vpc_id
  aws_public_subnet_ids  = local.aws_public_subnet_ids
  aws_security_group_id  = [local.aws_security_groups["lb"]]

  aws_region  = var.aws_region
  domain_name = var.domain_name
  is_prod     = local.is_prod
}

module "ecs_cluster" {
  source      = "../../modules/ecs_cluster"
  name_prefix = local.name_prefix

  aws_vpc_id = local.aws_vpc_id

  aws_account_number = var.aws_account_number
  aws_profile        = var.aws_profile
  aws_region         = var.aws_region

  aws_db_master_user_secret = module.rds.master_user_secret
  aws_db_instance_id        = module.rds.aws_db_instance_id

  remote_write_enabled         = var.observability_collection_enabled
  aws_prometheus_workspace_arn = try(local.prometheus.arn, null)

  bloom_dbseed_image = local.bloom_dbseed_image

  ecs_logs_retention_days = local.ecs_logs_retention_days


  secretsmanager_api_jwt_signing_key_arn           = module.secretsmanager.api_key_secret_arns["api_jwt_signing_key"]
  secretsmanager_mapbox_api_key_arn                = module.secretsmanager.api_key_secret_arns["mapbox_api_key"]
  secretsmanager_google_translate_api_key_arn      = module.secretsmanager.api_key_secret_arns["google_translate_api_key"]
  secretsmanager_public_site_revalidate_secret_arn = module.secretsmanager.api_key_secret_arns["public_site_revalidate_secret"]
  secretsmanager_admin_password_arn                = module.secretsmanager.admin_password_secret_arn

  ses_identity_arns = concat(
    module.ses.identity_arns,
    [for id in var.shared_ses_identities : "arn:aws:ses:${var.aws_region}:${var.aws_account_number}:identity/${id}"],
  )
  sms_phone_number_arn = module.sms.sms_phone_number_arn
}

module "ecs_api_service" {
  depends_on = [
    module.rds,
    module.security_groups,
    module.ecs_dbinit_task,
  ]

  source      = "../../modules/ecs_services/ecs_api_service"
  name_prefix = local.name_prefix

  bloom_api_image    = local.images.bloom_api
  bloom_api_env_vars = local.services.bloom_api.env_vars

  aws_region = var.aws_region

  aws_ecs_cluster_name = module.ecs_cluster.cluster_name
  aws_ecs_cluster_arn  = module.ecs_cluster.arn

  aws_rds_address = module.rds.aws_db_address

  aws_s3_private_bucket_id = module.s3.private_bucket_id
  aws_s3_public_bucket_id  = module.s3.public_bucket_id

  aws_iam_role_bloom_ecs_arn       = module.ecs_cluster.aws_iam_role_bloom_ecs_arns["api"]
  aws_iam_role_bloom_container_arn = module.ecs_cluster.aws_iam_role_bloom_container_arns["api"]

  aws_cloudwatch_log_group_name = module.ecs_cluster.aws_task_log_group_names["bloom-api"]

  aws_private_subnet_ids = local.aws_private_subnet_ids
  aws_security_group_id  = local.aws_security_groups["api"]

  google_translate_settings = var.google_translate_settings

  aws_service_discovery_http_namespace        = module.ecs_cluster.aws_service_discovery_http_namespace
  aws_service_discovery_private_dns_namespace = module.ecs_cluster.aws_service_discovery_private_dns_namespace

  otel_sidecar_container = module.observability.otel_sidecar_containers["api"]
  otel_sidecar_env_vars  = module.observability.otel_env_vars

  resource_limits = local.services.bloom_api.resource_limits

  service_task_autoscaling_config = {
    cpu_target    = var.service_autoscaling_targets.cpu_target
    memory_target = var.service_autoscaling_targets.memory_target

    min_tasks = local.services.bloom_api.autoscaling.min_tasks
    max_tasks = local.services.bloom_api.autoscaling.max_tasks
  }

  bloom_api_sms_config = var.bloom_api_sms_config
  sms_phone_number     = module.sms.sms_phone_number

  secretsmanager_api_jwt_signing_key_arn           = module.secretsmanager.api_key_secret_arns["api_jwt_signing_key"]
  secretsmanager_google_translate_api_key_arn      = module.secretsmanager.api_key_secret_arns["google_translate_api_key"]
  secretsmanager_public_site_revalidate_secret_arn = module.secretsmanager.api_key_secret_arns["public_site_revalidate_secret"]
}

module "ecs_site_partners_service" {
  count = var.certificate_validated ? 1 : 0

  depends_on = [
    module.ecs_api_service,
    module.security_groups,
    module.ecs_dbseed_task,
  ]

  source      = "../../modules/ecs_services/ecs_site_partners_service"
  name_prefix = local.name_prefix

  image = local.images.bloom_partners_site

  aws_region          = var.aws_region
  aws_ecs_cluster_arn = module.ecs_cluster.arn

  aws_ecs_cluster_name = module.ecs_cluster.cluster_name

  aws_iam_role_bloom_ecs_arn       = module.ecs_cluster.aws_iam_role_bloom_ecs_arns["site-partners"]
  aws_iam_role_bloom_container_arn = module.ecs_cluster.aws_iam_role_bloom_container_arns["site-partners"]

  aws_cloudwatch_log_group_name = module.ecs_cluster.aws_task_log_group_names["bloom-site-partners"]

  aws_private_subnet_ids = local.aws_private_subnet_ids
  aws_security_group_id  = local.aws_security_groups["site-partners"]

  env_vars = merge(module.observability.otel_env_vars, local.services.bloom_partners_site.env_vars)

  aws_service_discovery_http_namespace_arn = module.ecs_cluster.aws_service_discovery_http_namespace_arn

  otel_sidecar_container = module.observability.otel_sidecar_containers["site-partners"]

  aws_lb_target_group_site_partners_arn = module.alb[0].aws_lb_target_group_site_partners_arn

  resource_limits = local.services.bloom_partners_site.resource_limits

  service_task_autoscaling_config = {
    cpu_target    = var.service_autoscaling_targets.cpu_target
    memory_target = var.service_autoscaling_targets.memory_target

    min_tasks = local.services.bloom_partners_site.autoscaling.min_tasks
    max_tasks = local.services.bloom_partners_site.autoscaling.max_tasks
  }

  secretsmanager_mapbox_api_key_arn = module.secretsmanager.api_key_secret_arns["mapbox_api_key"]
}


module "ecs_site_public_service" {
  count = var.certificate_validated ? 1 : 0

  depends_on = [
    module.ecs_api_service,
    module.security_groups,
    module.ecs_dbseed_task
  ]

  source      = "../../modules/ecs_services/ecs_site_public_service"
  name_prefix = local.name_prefix

  image = local.images.bloom_public_site

  aws_region          = var.aws_region
  aws_ecs_cluster_arn = module.ecs_cluster.arn

  aws_ecs_cluster_name = module.ecs_cluster.cluster_name

  aws_iam_role_bloom_ecs_arn       = module.ecs_cluster.aws_iam_role_bloom_ecs_arns["site-public"]
  aws_iam_role_bloom_container_arn = module.ecs_cluster.aws_iam_role_bloom_container_arns["site-public"]

  aws_cloudwatch_log_group_name = module.ecs_cluster.aws_task_log_group_names["bloom-site-public"]

  aws_private_subnet_ids = local.aws_private_subnet_ids
  aws_security_group_id  = local.aws_security_groups["site-public"]

  env_vars = merge(module.observability.otel_env_vars, local.services.bloom_public_site.env_vars)

  aws_service_discovery_http_namespace_arn       = module.ecs_cluster.aws_service_discovery_http_namespace_arn
  aws_service_discovery_private_dns_namespace_id = module.ecs_cluster.aws_service_discovery_private_dns_namespace.id

  otel_sidecar_container = module.observability.otel_sidecar_containers["site-public"]

  aws_lb_target_group_site_public_arn = module.alb[0].aws_lb_target_group_site_public_arn

  resource_limits = local.services.bloom_public_site.resource_limits

  service_task_autoscaling_config = {
    cpu_target    = var.service_autoscaling_targets.cpu_target
    memory_target = var.service_autoscaling_targets.memory_target

    min_tasks = local.services.bloom_public_site.autoscaling.min_tasks
    max_tasks = local.services.bloom_public_site.autoscaling.max_tasks
  }

  secretsmanager_mapbox_api_key_arn                = module.secretsmanager.api_key_secret_arns["mapbox_api_key"]
  secretsmanager_public_site_revalidate_secret_arn = module.secretsmanager.api_key_secret_arns["public_site_revalidate_secret"]
}

resource "time_sleep" "on_dbinit_container_role_creation" {
  depends_on = [
    module.ecs_cluster
  ]
  create_duration = "30s"
}

module "ecs_dbinit_task" {
  depends_on = [
    time_sleep.on_dbinit_container_role_creation,
    module.security_groups,
  ]

  source      = "../../modules/ecs_tasks/ecs_dbinit_task"
  name_prefix = local.name_prefix

  aws_profile         = var.aws_profile
  aws_region          = var.aws_region
  aws_ecs_cluster_arn = module.ecs_cluster.arn

  aws_db_address            = module.rds.aws_db_address
  aws_db_instance_id        = module.rds.aws_db_instance_id
  aws_db_master_username    = module.rds.master_username
  aws_db_master_user_secret = module.rds.master_user_secret

  aws_iam_role_bloom_ecs_arn       = module.ecs_cluster.aws_iam_role_bloom_ecs_arns["dbinit"]
  aws_iam_role_bloom_container_arn = module.ecs_cluster.aws_iam_role_bloom_container_arns["dbinit"]

  aws_cloudwatch_log_group_name = module.ecs_cluster.aws_task_log_group_names["bloom-dbinit"]

  aws_private_subnet_ids = local.aws_private_subnet_ids
  aws_security_group_id  = local.aws_security_groups["dbinit"]

  bloom_dbinit_run_number = local.services.bloom_dbinit.run_number
  bloom_dbinit_image      = local.images.bloom_dbinit
}

# Avoids the error:
#
# module.bloom_deployment.null_resource.bloom_dbseed_run (local-exec): An error occurred
# (ClientException) when calling the RunTask operation: ECS was unable to assume the role
# 'arn:aws:iam::x:role/bloom-dbseed-container' that was provided for this task.
resource "time_sleep" "on_dbseed_container_role_creation" {
  count = local.bloom_dbseed_image == "" ? 0 : 1

  depends_on = [
    module.ecs_cluster
  ]

  create_duration = "30s"
}

module "ecs_dbseed_task" {
  depends_on = [
    module.security_groups,
    time_sleep.on_dbseed_container_role_creation,
    module.ecs_dbinit_task,
    module.ecs_api_service, # need API to apply migrations before seed can run.
  ]

  source      = "../../modules/ecs_tasks/ecs_dbseed_task"
  name_prefix = local.name_prefix
  count       = local.bloom_dbseed_image == "" ? 0 : 1

  aws_profile         = var.aws_profile
  aws_region          = var.aws_region
  aws_ecs_cluster_arn = module.ecs_cluster.arn

  aws_db_address     = module.rds.aws_db_address
  aws_db_instance_id = module.rds.aws_db_instance_id

  aws_iam_role_bloom_ecs_arn       = module.ecs_cluster.aws_iam_role_bloom_ecs_arns["dbseed"]
  aws_iam_role_bloom_container_arn = module.ecs_cluster.aws_iam_role_bloom_container_arns["dbseed"]

  aws_cloudwatch_log_group_name = module.ecs_cluster.aws_task_log_group_names["bloom-dbseed"]

  aws_private_subnet_ids = local.aws_private_subnet_ids
  aws_security_group_id  = local.aws_security_groups["dbseed"]

  bloom_dbseed_run_number = local.services.bloom_dbseed.run_number
  bloom_dbseed_image      = local.bloom_dbseed_image
  bloom_dbseed_env_vars   = local.dbseed_env_vars

  secretsmanager_admin_password_arn = module.secretsmanager.admin_password_secret_arn

  domain_name       = var.domain_name
  jurisdiction_name = var.jurisdiction_name
  is_prod           = local.is_prod
}

module "rds" {
  source      = "../../modules/rds"
  name_prefix = local.name_prefix

  aws_region                     = var.aws_region
  aws_private_subnet_ids         = local.aws_private_subnet_ids
  aws_security_group_bloom_db_id = local.aws_security_groups["db"]

  database_config = local.database_config

  is_prod = local.is_prod
}

module "s3" {
  source      = "../../modules/s3"
  name_prefix = local.name_prefix

  aws_region = var.aws_region

  bloom_api_container_iam_role_arn = module.ecs_cluster.aws_iam_role_bloom_container_arns["api"]

  domain_name = var.domain_name
  is_prod     = local.is_prod
}

module "secretsmanager" {
  source      = "../../modules/secretsmanager"
  name_prefix = local.name_prefix

  create_admin_password = local.create_admin_password

  aws_profile = var.aws_profile
  aws_region  = var.aws_region
}

module "ses" {
  source = "../../modules/ses"

  aws_region     = var.aws_region
  ses_identities = var.ses_identities
}

module "sms" {
  source = "../../modules/sms"

  aws_region           = var.aws_region
  bloom_api_sms_config = var.bloom_api_sms_config
}

