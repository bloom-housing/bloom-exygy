output "jurisdiction" {
  value       = local.spec.jurisdiction_name
  description = "Jurisdiction this state file belongs to."

  precondition {
    condition     = length(local.my_duplicate_hostnames) == 0
    error_message = "Another jurisdiction's spec sheet uses the same host name (domain_name or partners.<domain_name>): ${jsonencode(local.my_duplicate_hostnames)}"
  }
  precondition {
    condition     = length(local.my_duplicate_ses_identities) == 0
    error_message = "This jurisdiction's ses_identities are also created by another spec sheet, or by bloomberg_shared (the shared settings), in the same region: ${jsonencode(local.my_duplicate_ses_identities)}"
  }
}

output "certificate_status" {
  value       = module.jurisdiction.certificate_status
  description = "Set certificate_validated: true in the spec sheet once this is ISSUED."
}

output "dns_records" {
  value       = module.jurisdiction.dns_records
  description = "DNS records this jurisdiction's client must add: certificate validation, the site's domains, and SES DKIM."
}

output "sms_phone_number" {
  value       = module.jurisdiction.sms_phone_number
  description = "Phone number the Bloom API sends SMS from, if SMS is configured."
}

output "admin_password_secret_arn" {
  value       = module.jurisdiction.admin_password_secret_arn
  description = "Secrets Manager secret holding the initial password of the admin dbseed creates, or null."
}
