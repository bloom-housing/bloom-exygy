# Inline policy on the permission set.
data "aws_iam_policy_document" "state" {
  statement {
    # Allow operations on the Tofu State files.
    actions = [
      "s3:DeleteObject",
      "s3:GetObject",
      "s3:ListBucket",
      "s3:PutObject",
      "s3:PutObjectAcl",
    ]
    resources = concat(
      [
        "arn:aws:s3:::${var.bloom_deployment_tofu_state_bucket_name}",
        "arn:aws:s3:::${var.bloom_deployment_tofu_state_bucket_name}/${var.bloom_deployment_tofu_state_file_prefix}/state",
        "arn:aws:s3:::${var.bloom_deployment_tofu_state_bucket_name}/${var.bloom_deployment_tofu_state_file_prefix}/state.tflock",
      ],
      # Every state file (and its .tflock) under each extra prefix, e.g. bloomberg/<jurisdiction>/.
      [
        for prefix in var.additional_tofu_state_key_prefixes :
        "arn:aws:s3:::${var.bloom_deployment_tofu_state_bucket_name}/${prefix}/*"
      ],
    )
  }

  dynamic "statement" {
    # Read-only: the configuration the deployments read (e.g. bloomberg-config/<jurisdiction>/
    # jurisdiction-spec.yaml). Only admins write it, so a deploy can't change its own inputs.
    for_each = length(var.read_only_config_key_prefixes) > 0 ? [1] : []
    content {
      # The aws_s3_object data source reads the exact version it found (the bucket is versioned),
      # which needs GetObjectVersion as well.
      actions = ["s3:GetObject", "s3:GetObjectVersion"]
      resources = [
        for prefix in var.read_only_config_key_prefixes :
        "arn:aws:s3:::${var.bloom_deployment_tofu_state_bucket_name}/${prefix}/*"
      ]
    }
  }
}
