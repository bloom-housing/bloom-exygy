# Reads the jurisdictions' spec sheets and the shared settings from S3, so the client-identifying
# configuration never lives in this (public) repository:
#
#   s3://<bucket>/<prefix>/<jurisdiction_name>/jurisdiction-spec.yaml
#   s3://<bucket>/<prefix>/_shared/shared_settings.yaml
#
# Edit them with infra/scripts/bloomberg-config.sh, which uploads them as text/yaml. The AWS
# provider only returns the body of text objects, so anything uploaded as binary reads as empty and
# fails the postconditions below.
#
# Each spec sheet's directory must equal its jurisdiction_name, so one key can only ever hold one
# jurisdiction, and two spec sheets can't claim the same name.

locals {
  shared_settings_key = "${var.prefix}/_shared/shared_settings.yaml"

  # <prefix>/<name>/jurisdiction-spec.yaml only; "_shared" and anything nested deeper are skipped.
  spec_keys = toset([
    for k in data.aws_s3_objects.all.keys : k
    if can(regex("^${var.prefix}/[a-z][a-z0-9-]*/jurisdiction-spec\\.yaml$", k))
  ])
}

data "aws_s3_objects" "all" {
  bucket = var.bucket
  prefix = "${var.prefix}/"
}

data "aws_s3_object" "spec" {
  for_each = local.spec_keys

  bucket = var.bucket
  key    = each.key

  lifecycle {
    postcondition {
      condition     = self.body != ""
      error_message = "s3://${var.bucket}/${each.key} is empty, or wasn't uploaded as text. Upload it with scripts/bloomberg-config.sh, which sets --content-type text/yaml."
    }
    postcondition {
      condition     = try(yamldecode(self.body).jurisdiction_name, null) == split("/", each.key)[length(split("/", each.key)) - 2]
      error_message = "s3://${var.bucket}/${each.key} must set jurisdiction_name to the name of its directory."
    }
  }
}

data "aws_s3_object" "shared_settings" {
  bucket = var.bucket
  key    = local.shared_settings_key

  lifecycle {
    postcondition {
      condition     = self.body != ""
      error_message = "s3://${var.bucket}/${local.shared_settings_key} is empty, or wasn't uploaded as text. Upload it with scripts/bloomberg-config.sh, which sets --content-type text/yaml."
    }
  }
}

locals {
  specs = {
    for k, o in data.aws_s3_object.spec : yamldecode(o.body).jurisdiction_name => yamldecode(o.body)
  }
}
