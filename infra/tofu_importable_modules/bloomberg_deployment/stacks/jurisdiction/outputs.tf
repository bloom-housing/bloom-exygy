# output "aws_db_dns_name" {
#   value       = module.bloom_deployment.db_dns_name
#   description = "DNS name of the database."
# }

# output "aws_lb_dns_name" {
#   value       = module.bloom_deployment.lb_dns_name
#   description = "DNS name of the load balancer."
# }

# output "certificate_details" {
#   value = {
#     certificate_arn    = var.aws_certificate_arn.arn
#     certificate_status = var.aws_certificate_arn.status
#     expires_at         = var.aws_certificate_arn.not_after
#     managed_renewal = {
#       eligible = var.aws_certificate_arn.renewal_eligibility
#       status   = var.aws_certificate_arn.renewal_summary
#     }
#     validation_dns_records = var.aws_certificate_arn.domain_validation_options
#   }
#   description = "DNS records required to be manually added for the LB TLS certificate to be issued."
# }

# output "grafana_url" {
#   value       = module.bloom_deployment.grafana_url
#   description = "URL of the managed grafana workspace."
# }

# output "ses_details" {
#   value       = module.bloom_deployment.ses_details
#   description = "Details for the SES email address identity."
# }