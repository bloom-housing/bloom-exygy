terraform {
  # 1.8 is the first OpenTofu release that allows variables and locals in the backend block, which
  # is what gives every jurisdiction its own state file.
  required_version = ">= 1.8"

  required_providers {
    aws = {
      version = "6.21.0"
      source  = "hashicorp/aws"
    }
  }

  # One state file per jurisdiction, each in its own folder:
  #   s3://<bucket>/bloomberg/<jurisdiction>/terraform.tfstate
  # A root module only has one backend, so jurisdictions are deployed one at a time (see run.sh)
  # rather than with for_each in a single run, which would put them all in one state file.
  backend "s3" {
    profile      = local.aws_profile != "" ? local.aws_profile : null
    region       = local.tofu_state_bucket_region
    bucket       = local.tofu_state_bucket_name
    key          = "${local.tofu_state_key_prefix}/${var.jurisdiction}/terraform.tfstate"
    use_lockfile = true
  }
}
