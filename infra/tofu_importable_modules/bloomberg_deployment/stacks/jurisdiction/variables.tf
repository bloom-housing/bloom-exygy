# Jurisdiction
variable "jurisdiction_name" {
  type        = string
  description = "Name of the jurisdiction to deploy for. Every resource is tagged with it through the AWS provider's default_tags, which the calling root module must set (enforced in tags.tf)."
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.jurisdiction_name))
    error_message = "Must be lowercase letters, numbers and dashes, start with a letter, and not end with a dash."
  }

  # The tightest AWS name limit is 32 characters for load balancers and target groups, and the
  # longest such name is "bloom-<jurisdiction>-partners".
  validation {
    condition     = length(var.jurisdiction_name) <= 17
    error_message = "Must be 17 characters or fewer so resource names fit within AWS's 32-character load balancer and target group name limit."
  }
}

variable "domain_name" {
  type        = string
  description = "Domain name the bloom deployment will be served on"
}

variable "certificate_validated" {
  type        = bool
  description = "Set to true once the TLS certificate for domain_name is ISSUED, i.e. after the DNS records in the certificate_validation output have been added. Until then the load balancer and the public and partners sites are not created, since the HTTPS listener needs an issued certificate."
  default     = false
  nullable    = false
}

variable "env_type" { # TODO move validations into top level module
  type        = string
  description = "Type of environment this deployment is going in."
  validation {
    condition = (
      var.env_type == "dev" ||
      var.env_type == "production"
    )
    error_message = "Must be 'dev' or 'production'."
  }
}

variable "google_translate_settings" {
  type = object({
    project_id = string
    iam_user   = string
  })
  description = "Google Translate API settings. project_id is the Google Cloud project ID. iam_user is the email of the service account."
  default     = null
  validation {
    condition = var.google_translate_settings == null || (
      var.google_translate_settings.project_id != "" && var.google_translate_settings.iam_user != ""
    )
    error_message = "project_id and iam_user must not be empty strings."
  }
}

# AWS
## General
variable "aws_account_number" {
  type        = string
  description = "AWS account number that is being configured."
}

variable "aws_profile" {
  type        = string
  description = "Optional AWS CLI profile to use when running aws commands in local-exec provisioners. IMPORTANT: if not specified, you must authenticate the AWS CLI some other way like with environment variables."
  default     = ""
  nullable    = false
}

variable "aws_region" {
  type        = string
  description = "Region to deploy AWS resources to"
  validation {
    condition = (
      var.aws_region == "us-east-1" ||
      var.aws_region == "us-east-2" ||
      var.aws_region == "us-west-1" ||
      var.aws_region == "us-west-2"
    )
    error_message = "Must be 'us-east-1', 'us-east-2', 'us-west-1', or 'us-west-2'."
  }
}

## ECS
variable "ecs_logs_retention_days" {
  description = "How long ECS task logs are retained. Default is provided based on the env_type setting."
  type        = number
  default     = null
}

## RDS / Database
variable "database_config" {
  description = "Settings for the Bloom database. Defaults are provided based on the env_type setting."
  type = object({
    # Pricing: https://aws.amazon.com/rds/postgresql/pricing/?pg=pr&loc=3
    # Machine specs: https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.DBInstanceClass.Summary.html#hardware-specifications.burstable-inst-classes
    instance_class        = string
    starting_storage_gb   = number
    max_storage_gb        = number
    backup_retention_days = number
    db_high_availability  = bool
  })
  default = null
}

# TODO
locals {
  database_config = var.database_config != null ? var.database_config : (local.is_prod ? {
    # Prod defaults
    instance_class        = "db.t4g.medium"
    starting_storage_gb   = 10
    max_storage_gb        = 100
    backup_retention_days = 30
    db_high_availability  = true
    } : {
    # Non-prod defaults
    instance_class        = "db.t4g.micro"
    starting_storage_gb   = 5 # minimum
    max_storage_gb        = 10
    backup_retention_days = 7
    db_high_availability  = false
  })
}

variable "db_high_availability" {
  type        = bool
  description = "Whether to setup the database across multiple Availability Zones"
  default     = false
}

## SES
variable "shared_ses_identities" {
  type        = list(string)
  description = "SES identities shared by every jurisdiction in the account, created by tofu_root_modules/bloomberg_shared. The Bloom API may send from these as well as from ses_identities."
  default     = []
  nullable    = false
}

variable "ses_identities" {
  type        = list(string)
  description = "SES email identities to create. Can either be individual email addresses or domains. If SES in this Bloom deployment will not be taken out of sandbox mode, identities for both sender and receiver email address must be validated for email to be succefully delivered."
  default     = []
  nullable    = false
}

## Network
variable "shared_network_name" {
  type        = string
  description = "Name tag of the VPC shared by every jurisdiction, created by tofu_root_modules/bloomberg_shared. Its subnets and PrivateLink endpoint security groups are looked up from it."
  default     = "bloom-shared"
  nullable    = false
}

variable "network" {
  type = object({
    vpc_id                         = string
    private_subnet_ids             = list(string)
    public_subnet_ids              = list(string)
    privatelink_security_group_ids = map(string)
  })
  description = "VPC to deploy into, when the calling root module creates it itself (modules/vpc). Null, the default, looks up the shared VPC named shared_network_name."
  default     = null
}

variable "vpc_peering_settings" {
  type = object({
    aws_account_number        = number
    allowed_security_group_id = string
  })
  description = "If not null, processes in allowed_security_group_id in a peered VPC are allowed to send traffic to this jurisdiction's database. The peering connection and its routes are shared, and are set up in tofu_root_modules/bloomberg_shared (vpc_peerings)."
  default     = null
  validation {
    condition = var.vpc_peering_settings == null || (
      var.vpc_peering_settings.aws_account_number != 0 &&
      var.vpc_peering_settings.allowed_security_group_id != ""
    )
    error_message = "All fields of vpc_peering_settings must be set to non-empty values."
  }
}

# Bloom
## Images

variable "base_deployment_image" {
  type        = string
  description = "The git sha of the container images to deploy. Each service's image is <image_registry>/<service>:gitsha-<this value>, unless that service's image_override in bloom_services_config is set."
  nullable    = false

  validation {
    condition     = can(regex("^[0-9a-f]{7,40}$", var.base_deployment_image))
    error_message = "base_deployment_image must be a git sha (7 to 40 lowercase hex characters), not a full image reference. Set it in the shared settings (bloomberg-config/_shared/shared_settings.yaml) for every jurisdiction, or in a jurisdiction's spec sheet to override it."
  }
}

variable "otel_collector_image" {
  type        = string
  description = "OpenTelemetry collector sidecar image, built by .github/workflows/docker_image_build.yml from infra/aws_otel_collector, whose config labels every series with the jurisdiction. Upstream Bloom's aws-otel-collector image doesn't, so the dashboards would show nothing. With :latest, ECS picks up a new build whenever a task starts; pin a :gitsha-<sha> tag with bloom_services_config.bloom_otel_collector.image_override to control rollouts."
  default     = "ghcr.io/bloom-housing/bloom-exygy/aws-otel-collector:latest"
  nullable    = false
}

variable "image_registry" {
  type        = string
  description = "Registry and path the Bloom service images are pulled from."
  default     = "ghcr.io/bloom-housing/bloom"
  nullable    = false
}

variable "bloom_services_config" {
  type = object({
    bloom_api = optional(object({
      image_override = optional(string, "")
      env_vars       = optional(map(string), {})
      resource_limits = optional(object({
        vcpu       = optional(number, 1 * 1024) # 1 CPU
        memory_mib = optional(number, 2 * 1024) # 2GiB
      }), {})
      autoscaling = optional(object({
        min_tasks = optional(number, 1)
        max_tasks = optional(number, 2)
      }), {})
    }), {})

    bloom_partners_site = optional(object({
      image_override = optional(string, "")
      env_vars       = optional(map(string), {})
      resource_limits = optional(object({
        vcpu       = optional(number, 2 * 1024) # 2 CPU
        memory_mib = optional(number, 4 * 1024) # 4GiB
      }), {})
      autoscaling = optional(object({
        min_tasks = optional(number, 1)
        max_tasks = optional(number, 2)
      }), {})
    }), {})

    bloom_public_site = optional(object({
      image_override = optional(string, "")
      env_vars       = optional(map(string), {})
      resource_limits = optional(object({
        vcpu       = optional(number, 2 * 1024) # 2 CPU
        memory_mib = optional(number, 6 * 1024) # 6GiB
      }), {})
      autoscaling = optional(object({
        min_tasks = optional(number, 1)
        max_tasks = optional(number, 2)
      }), {})
    }), {})

    bloom_dbinit = optional(object({
      image_override = optional(string, "")
      # Change to trigger another run of the dbinit process.
      run_number = optional(number, 1)
    }), {})

    bloom_dbseed = optional(object({
      # Creates the jurisdiction (and, with DBSEED_ENVIRONMENT_TYPE=staging, sample data). Opt-in
      # per jurisdiction. Settings are DBSEED_* env vars; see api/.env.template in Bloom.
      enabled        = optional(bool, false)
      image_override = optional(string, "")
      env_vars       = optional(map(string), {})
      # Change to trigger another run of the dbseed process.
      run_number = optional(number, 1)
    }), {})

    bloom_otel_collector = optional(object({
      image_override = optional(string, "")
    }), {})
  })

  description = "Per-service configuration. Every field is optional and falls back to the defaults above."
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for svc in ["bloom_api", "bloom_partners_site", "bloom_public_site"] :
      var.bloom_services_config[svc].autoscaling.min_tasks > 0 &&
      var.bloom_services_config[svc].autoscaling.min_tasks <= var.bloom_services_config[svc].autoscaling.max_tasks
    ])
    error_message = "For each service, autoscaling.min_tasks must be greater than 0 and less than or equal to autoscaling.max_tasks."
  }

  # The public site's build calls process.env.jurisdictionName.replace(...) while prerendering, so
  # without it the container crashes on start. Checked here so this fails at plan, not in ECS.
  validation {
    condition     = trimspace(lookup(var.bloom_services_config.bloom_public_site.env_vars, "JURISDICTION_NAME", "")) != ""
    error_message = "bloom_services_config.bloom_public_site.env_vars.JURISDICTION_NAME is required: set it to the jurisdiction's name in the database (the one dbseed created, e.g. Bloomington)."
  }

  # dbseed takes its jurisdiction name from JURISDICTION_NAME, so overriding it with a different
  # name would seed a jurisdiction the public site can't find.
  validation {
    condition = !contains(keys(var.bloom_services_config.bloom_dbseed.env_vars), "DBSEED_JURISDICTION_NAME") || (
      var.bloom_services_config.bloom_dbseed.env_vars["DBSEED_JURISDICTION_NAME"] == lookup(var.bloom_services_config.bloom_public_site.env_vars, "JURISDICTION_NAME", "")
    )
    error_message = "bloom_services_config.bloom_dbseed.env_vars.DBSEED_JURISDICTION_NAME must equal bloom_public_site.env_vars.JURISDICTION_NAME. Leave it out: dbseed uses JURISDICTION_NAME by default."
  }

  # The spec is stored in S3 and copied into the task definition, so it's no place for a password.
  validation {
    condition     = !contains(keys(var.bloom_services_config.bloom_dbseed.env_vars), "DBSEED_ADMIN_PASSWORD")
    error_message = "Don't set DBSEED_ADMIN_PASSWORD in the spec. Setting DBSEED_ADMIN_EMAIL generates the password in Secrets Manager (see the admin_password_secret_arn output)."
  }
}

variable "service_autoscaling_targets" {
  type = object({
    cpu_target    = number
    memory_target = number
  })
  description = "Utilization targets (percent) shared by the autoscaling policies of every service."
  default = {
    cpu_target    = 50
    memory_target = 50
  }
  nullable = false
}

### API Backend
variable "bloom_api_sms_config" {
  description = "SMS configuration for the Bloom API using AWS Pinpoint SMS Voice V2. When set, provisions a phone number and configures the API to send SMS via AWS."
  type = object({
    number_type = optional(string, "LONG_CODE")
  })
  default = null
  validation {
    condition = var.bloom_api_sms_config == null || contains(
      ["LONG_CODE", "TOLL_FREE", "SHORT_CODE", "TEN_DLC"],
      var.bloom_api_sms_config.number_type
    )
    error_message = "number_type must be one of: LONG_CODE, TOLL_FREE, SHORT_CODE, TEN_DLC."
  }
}

### OTEL Collection

variable "observability_collection_enabled" {
  type        = bool
  description = "Run an OpenTelemetry collector sidecar next to the API and sites, sending their metrics to the central Prometheus workspace created by bloomberg_shared."
  default     = false
  nullable    = false
}

variable "observability_region" {
  type        = string
  description = "Region of the central Prometheus workspace. tofu_root_modules/bloomberg/jurisdiction passes observability_region from the shared settings (bloomberg-config/_shared/shared_settings.yaml in S3)."
  default     = "us-west-2"
  nullable    = false
}

variable "prometheus_workspace" {
  type = object({
    arn      = string
    endpoint = string
  })
  description = "Prometheus workspace in observability_region to send metrics to, when the calling root module creates it itself (modules/central_observability). Null, the default, looks up the one with the alias observability_workspace_alias."
  default     = null
}

variable "observability_workspace_alias" {
  type        = string
  description = "Alias of the central Prometheus workspace. Keep in sync with tofu_root_modules/bloomberg_shared."
  default     = "bloom-shared"
  nullable    = false
}
