terraform {
  required_version = ">= 1.8"

  required_providers {
    aws = {
      version = "6.21.0"
      source  = "hashicorp/aws"
    }
  }

  # This client's own state file, and only this client's. Nothing else writes to it.
  backend "s3" {
    profile      = var.aws_profile != "" ? var.aws_profile : null
    region       = "us-east-1"
    bucket       = "bloom-core-tofu-state-files"
    key          = local.tofu_state_key
    use_lockfile = true
  }
}
