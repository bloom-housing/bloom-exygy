# RDS, Secrets Manager (and the KMS lookups they need), and the Bloom file storage S3 buckets.
data "aws_iam_policy_document" "data_stores" {
  statement {
    # https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.IAM.ServiceLinkedRoles.html
    actions = [
      "iam:CreateServiceLinkedRole",
    ]
    resources = [
      "arn:aws:iam::${var.bloom_deployment_aws_account_number}:role/aws-service-role/rds.amazonaws.com/AWSServiceRoleForRDS",
    ]
    condition {
      test     = "StringLike"
      variable = "iam:AWSServiceName"
      values   = ["rds.amazonaws.com"]
    }
  }
  statement {
    # Allow listing all secrets and allow RDS to create a KMS key secret when the DB instance is
    # created.
    actions = [
      "kms:DescribeKey",
      "secretsmanager:CreateSecret",
      "secretsmanager:ListSecrets",
    ]
    resources = ["*"]
  }
  statement {
    # The database's master password secret (manage_master_user_password) is created by RDS, named
    # rds!db-<id>, with the database's tags. Creating a secret with tags also needs TagResource on
    # it, and the jurisdiction roots tag everything through the provider's default_tags.
    actions = [
      "secretsmanager:TagResource",
    ]
    resources = [
      "arn:aws:secretsmanager:${local.any_region_account}:secret:rds!db-*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow management of Bloom secrets.
    actions = [
      "secretsmanager:GetSecret",
      "secretsmanager:DeleteSecret",
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetResourcePolicy",
      "secretsmanager:PutResourcePolicy",
      "secretsmanager:PutSecretValue",
      "secretsmanager:GetSecretValue",
      "secretsmanager:TagResource",
      "secretsmanager:UntagResource",
    ]
    # Matches bloom-<secret> and bloom-<jurisdiction>-<secret>.
    resources = [
      "arn:aws:secretsmanager:${local.any_region_account}:secret:bloom-*admin-password*",
      "arn:aws:secretsmanager:${local.any_region_account}:secret:bloom-*api-jwt-signing-key*",
      "arn:aws:secretsmanager:${local.any_region_account}:secret:bloom-*google-translate-api-key*",
      "arn:aws:secretsmanager:${local.any_region_account}:secret:bloom-*mapbox-api-key*",
      "arn:aws:secretsmanager:${local.any_region_account}:secret:bloom-public-site-revalidate-secret*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow describing the Bloom DB.
    actions   = ["rds:DescribeDBInstances"]
    resources = ["arn:aws:rds:${local.any_region_account}:db:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/security_iam_id-based-policy-examples-create-and-modify-examples.html
    actions = [
      "rds:CreateDBInstance",
      "rds:CreateDBSnapshot",
      "rds:CreateDBSubnetGroup",
      "rds:DeleteDBInstance",
      "rds:DeleteDBSubnetGroup",
      "rds:DescribeDBInstances",
      "rds:DescribeDBSubnetGroups",
      "rds:ListTagsForResource",
      "rds:ModifyDBInstance",
      "rds:AddTagsToResource",
      "rds:RemoveTagsFromResource",
    ]
    # Matches both "bloom" and the per-jurisdiction "bloom-<jurisdiction>".
    resources = [
      "arn:aws:rds:${local.any_region_account}:db:bloom*",
      "arn:aws:rds:${local.any_region_account}:og:bloom*",
      "arn:aws:rds:${local.any_region_account}:pg:bloom*",
      "arn:aws:rds:${local.any_region_account}:snapshot:bloom-*db-finalsnapshot",
      "arn:aws:rds:${local.any_region_account}:subgrp:bloom*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow creating S3 buckets for Bloom file storage.
    actions = [
      "s3:CreateBucket",
      "s3:DeleteBucket",
      "s3:DeleteBucketPolicy",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:Get*",
      "s3:ListBucket",
      "s3:PutBucketCORS",
      "s3:PutBucketPolicy",
      "s3:PutBucketPublicAccessBlock",
      "s3:PutBucketTagging",
      "s3:PutLifecycleConfiguration",
    ]
    resources = ["arn:aws:s3:::bloom-*"]
  }
}
