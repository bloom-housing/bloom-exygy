# Production-like staging/QA environment. Runs the same stack as the bloomberg jurisdictions
# (stacks/jurisdiction), so infrastructure changes can be tried here first.
#
# The bloomberg jurisdictions share a VPC, Prometheus and Grafana that bloomberg_shared creates in
# their AWS account. This environment is alone in its account, so it creates its own here and passes
# them to the stack.
#
# Replaces bloom_prod, in the same account; see README.md.

locals {
  # Every resource name starts with "bloom-prodlike". Changing this renames, and so replaces, them.
  name        = "prodlike"
  name_prefix = "bloom-${local.name}"

  aws_account_number = "966936071156"
  aws_region         = "us-west-2"

  # The site is served on this and on partners.<domain_name>.
  domain_name = "core-prodlike.bloomhousing.dev"

  # These two must be false for the first apply. Then set both true and apply again.
  #
  # True once the certificate_status output is ISSUED: creates the load balancer and both sites.
  certificate_validated = false
  # True once the Grafana workspace exists: creates its data sources and dashboards.
  grafana_content_enabled = false

  # The bloomberg regions use 10.0.0.0/16 to 10.3.0.0/16. Not overlapping them keeps peering
  # possible. Changing this replaces the VPC and everything in it.
  vpc_cidr_range = "10.4.0.0/16"
}

provider "aws" {
  profile = var.aws_profile != "" ? var.aws_profile : null
  region  = local.aws_region

  # Refuse to touch any other account, whatever credentials are active.
  allowed_account_ids = [local.aws_account_number]

  # The stack fails the plan if Jurisdiction isn't its jurisdiction_name (tags.tf).
  default_tags {
    tags = {
      Project      = local.name_prefix
      Jurisdiction = local.name
    }
  }
}

module "vpc" {
  source = "../../tofu_importable_modules/bloomberg_deployment/modules/vpc"

  name_prefix    = local.name_prefix
  aws_region     = local.aws_region
  vpc_cidr_range = local.vpc_cidr_range

  # Saves the cost of a NAT gateway in each of the other two zones. If this one's zone fails, tasks
  # in every zone lose internet access, which is acceptable for a QA environment.
  single_nat_gateway = true
}

# ECS needs this to run tasks, and an account has only one.
resource "aws_iam_service_linked_role" "ecs" {
  aws_service_name = "ecs.amazonaws.com"
}

module "bloom" {
  # Creating an ECS cluster creates the role when it is missing, and creating it here then fails.
  depends_on = [aws_iam_service_linked_role.ecs]

  source = "../../tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction"

  jurisdiction_name = local.name
  # Same sizing and protections as production: a larger multi-AZ database with 30 days of backups,
  # and deletion protection on the database and load balancer.
  env_type = "production"

  aws_account_number = local.aws_account_number
  aws_profile        = var.aws_profile
  aws_region         = local.aws_region

  domain_name           = local.domain_name
  certificate_validated = local.certificate_validated

  network = {
    vpc_id                         = module.vpc.aws_vpc_id
    private_subnet_ids             = module.vpc.aws_private_subnet_ids
    public_subnet_ids              = module.vpc.aws_public_subnet_ids
    privatelink_security_group_ids = module.vpc.aws_privatelink_security_group_ids
  }

  observability_collection_enabled = var.observability_collection_enabled
  observability_region             = local.aws_region
  prometheus_workspace = {
    arn      = module.observability.aws_prometheus_workspace_arn
    endpoint = module.observability.prometheus_endpoint
  }

  # Lets the API send from bloom-no-reply@exygy.dev, once the DKIM records in the dns_records output
  # are added.
  ses_identities = ["exygy.dev"]

  google_translate_settings = {
    project_id = "100339497402124376379"
    iam_user   = "bloom-translate@bloom-320514.iam.gserviceaccount.com"
  }

  base_deployment_image = var.git_sha
  bloom_services_config = {
    bloom_api = {
      env_vars = {
        AUTH_LOCK_LOGIN_AFTER_FAILED_ATTEMPTS = "5"
        AUTH_LOCK_LOGIN_COOLDOWN              = "1800000"
        DUPLICATES_CLOSE_DATE                 = "\"2022-07-28 00:00 -08:00\""
        MFA_CODE_LENGTH                       = "5"
        MFA_CODE_VALID                        = "60000"
        THROTTLE_LIMIT                        = "100"
        THROTTLE_TTL                          = "180000"
        TIME_ZONE                             = "America/Los_Angeles"
      }
    }

    bloom_partners_site = {
      env_vars = {
        APPLICATION_EXPORT_AS_SPREADSHEET = "TRUE"
        SHOW_DUPLICATES                   = "TRUE"
        SHOW_LOTTERY                      = "FALSE"
        SHOW_SMS_MFA                      = "FALSE"
      }
    }

    bloom_public_site = {
      env_vars = {
        JURISDICTION_NAME      = "Los Angeles" # also the name dbseed creates
        LANGUAGES              = "en,es,zh,vi,tl,ko,hy,fa"
        MAX_BROWSE_LISTINGS    = "20"
        SHOW_MANDATED_ACCOUNTS = "TRUE"
        SHOW_NEW_SEEDS_DESIGNS = "TRUE"
      }
    }

    # The database starts empty, and the public site can't start without its jurisdiction.
    bloom_dbseed = {
      enabled = true
      # Change to run dbseed again. It keeps existing rows.
      run_number = 1
      env_vars = {
        # Only the jurisdiction. "staging" adds sample listings, and test users whose passwords are
        # public in the Bloom repository.
        DBSEED_ENVIRONMENT_TYPE   = "production"
        DBSEED_EMAIL_FROM_ADDRESS = "bloom-no-reply@exygy.dev"
        # First partners site admin. Their password is generated into the secret in the
        # admin_password_secret_arn output.
        DBSEED_ADMIN_EMAIL = "bloom-no-reply@exygy.dev"
      }
    }
  }
}
