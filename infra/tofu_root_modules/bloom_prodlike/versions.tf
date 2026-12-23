terraform {
  required_version = ">= 1.8"

  required_providers {
    aws = {
      version = "6.21.0"
      source  = "hashicorp/aws"
    }
    external = {
      version = "2.4.2"
      source  = "hashicorp/external"
    }
    grafana = {
      version = "4.28.2"
      source  = "hashicorp/grafana"
    }
  }

  # The same bucket as the bloomberg state files, under this deployment's own prefix.
  backend "s3" {
    profile      = var.aws_profile != "" ? var.aws_profile : null
    region       = "us-east-1"
    bucket       = "bloom-core-tofu-state-files"
    key          = "bloom-prodlike/state"
    use_lockfile = true
  }
}
