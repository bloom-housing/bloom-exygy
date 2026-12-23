output "certificate_status" {
  value       = module.bloom.certificate_status
  description = "Set certificate_validated = true in main.tf once this is ISSUED."
}

output "dns_records" {
  value       = module.bloom.dns_records
  description = "DNS records to add: certificate validation, DKIM for the SES identity, and the site's domains once certificate_validated is true."
}

output "aws_lb_dns_name" {
  value       = module.bloom.aws_lb_dns_name
  description = "DNS name of the load balancer. Null until certificate_validated is true."
}

output "admin_password_secret_arn" {
  value       = module.bloom.admin_password_secret_arn
  description = "Secrets Manager secret holding the initial password of the admin dbseed creates (DBSEED_ADMIN_EMAIL), or null."
}

output "grafana_url" {
  value       = module.observability.grafana_url
  description = "URL of the Grafana workspace."
}

# Lets an infrastructure-only apply keep the release that is already deployed.
output "deployed_git_sha" {
  value       = var.git_sha
  description = "git SHA of the Bloom images currently deployed."
}
