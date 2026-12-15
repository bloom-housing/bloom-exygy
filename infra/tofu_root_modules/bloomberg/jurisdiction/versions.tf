terraform {
  required_version = ">= 1.8"

  required_providers {
    aws = {
      version = "6.21.0"
      source  = "hashicorp/aws"
    }
  }

  # Each jurisdiction's own state file, and only that one: the key, like the spec sheet read in
  # main.tf, comes from var.jurisdiction_name, so a run can only ever pair a jurisdiction's
  # configuration with its own state. Switch jurisdictions with `tofu init -reconfigure`.
  backend "s3" {
    profile      = var.aws_profile != "" ? var.aws_profile : null
    region       = "us-east-1"
    bucket       = var.tofu_state_bucket
    key          = "bloomberg/${var.jurisdiction_name}/terraform.tfstate"
    use_lockfile = true
  }
}
