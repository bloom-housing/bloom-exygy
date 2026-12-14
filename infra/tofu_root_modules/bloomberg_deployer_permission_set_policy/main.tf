terraform {
  backend "s3" {
    profile      = local.sso_profile_id
    region       = local.tofu_state_bucket_region
    bucket       = local.tofu_state_bucket_name
    key          = "${local.tofu_state_key_prefix}/state"
    use_lockfile = true
  }
}

locals {
  bloom_deployment = "bloomberg-production"
  sso_profile_id   = "${local.bloom_deployment}-iam-admin"

  # Profile with IAM permissions in the bloom deployment account, used to create customer managed policies
  # the permission set references.
  deployer_sso_profile_id = "${local.bloom_deployment}-deployer-iam-admin"

  tofu_state_bucket_region = "us-east-1"
  tofu_state_bucket_name   = "bloom-core-tofu-state-files"
  tofu_state_key_prefix    = "${local.bloom_deployment}-deployer-permissionset-policy"

  iam_identity_center_region       = "us-east-1"
  iam_identity_center_instance_arn = "arn:aws:sso:::instance/ssoins-72233fa322bcade3"
  deployer_permission_set_arn      = "arn:aws:sso:::permissionSet/ssoins-72233fa322bcade3/ps-4cc6271642ee4c2f"

  bloom_deployment_aws_account_number     = "351280435014"
  bloom_deployment_aws_region             = "us-west-2"
  bloom_deployment_tofu_state_bucket_name = local.tofu_state_bucket_name
  bloom_deployment_tofu_state_file_prefix = local.bloom_deployment
}

provider "aws" {
  profile = local.sso_profile_id
  region  = local.iam_identity_center_region
}

provider "aws" {
  alias   = "deployment_account"
  profile = local.deployer_sso_profile_id
  region  = local.iam_identity_center_region
}

module "deployer_permission_set" {
  providers = {
    aws                    = aws
    aws.deployment_account = aws.deployment_account
  }

  # source = "git::https://github.com/bloom-housing/bloom.git//infra/tofu_importable_modules/bloom_deployer_permission_set_policy?ref=3de29045580ba129a7cee4030085e64edaa539de"
  source = "../../tofu_importable_modules/bloomberg_deployer_permission_set_policy"

  iam_identity_center_instance_arn = local.iam_identity_center_instance_arn
  permission_set_arn               = local.deployer_permission_set_arn

  bloom_deployment_aws_account_number     = local.bloom_deployment_aws_account_number
  bloom_deployment_aws_region             = local.bloom_deployment_aws_region
  bloom_deployment_tofu_state_bucket_name = local.bloom_deployment_tofu_state_bucket_name
  bloom_deployment_tofu_state_file_prefix = local.bloom_deployment_tofu_state_file_prefix

  # Multi-jurisdiction deployment in this account: tofu_root_modules/bloomberg and bloomberg_shared.
  additional_tofu_state_key_prefixes = ["bloomberg"]
  # Their spec sheets and shared settings (modules/spec_sheet_store), which admins edit.
  read_only_config_key_prefixes = ["bloomberg-config"]

  # Jurisdictions can be in any region the jurisdiction stack accepts (its aws_region validation).
  bloom_deployment_aws_regions = ["us-east-1", "us-east-2", "us-west-1", "us-west-2"]
}
