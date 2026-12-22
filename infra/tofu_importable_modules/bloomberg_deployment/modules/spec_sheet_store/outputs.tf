output "specs" {
  value       = local.specs
  description = "Every jurisdiction's decoded spec sheet, keyed by jurisdiction_name."
}

output "spec" {
  value       = var.jurisdiction_name == null ? null : lookup(local.specs, var.jurisdiction_name, null)
  description = "The decoded spec sheet of var.jurisdiction_name; null if that isn't set."

  precondition {
    condition     = var.jurisdiction_name == null || contains(keys(local.specs), coalesce(var.jurisdiction_name, "-"))
    error_message = "No spec sheet at s3://${var.bucket}/${var.prefix}/${coalesce(var.jurisdiction_name, "-")}/jurisdiction-spec.yaml. Create it with: scripts/bloomberg-config.sh push ${coalesce(var.jurisdiction_name, "-")}"
  }
}

output "shared_settings" {
  value       = yamldecode(data.aws_s3_object.shared_settings.body)
  description = "The decoded shared_settings.yaml."
}
