output "certificate_status" {
  value       = aws_acm_certificate.bloom.status
  description = "Status of the TLS certificate for domain_name. Set certificate_validated: true in the spec sheet once this is ISSUED."
}

output "dns_records" {
  value = {
    # Add these first. AWS issues the certificate once it sees them, usually within minutes.
    certificate_validation = [
      for o in aws_acm_certificate.bloom.domain_validation_options : {
        for_domain   = o.domain_name
        record_type  = o.resource_record_type
        record_name  = o.resource_record_name
        record_value = o.resource_record_value
      }
    ]

    # Points the jurisdiction's domains at its load balancer. Empty until certificate_validated is
    # true. An apex domain (example.org rather than housing.example.org) can't be a CNAME: use the
    # DNS provider's ALIAS/ANAME record type instead.
    site = var.certificate_validated ? [
      for name in [var.domain_name, "partners.${var.domain_name}"] : {
        record_type  = "CNAME"
        record_name  = name
        record_value = module.alb[0].lb_dns_name
      }
    ] : []

    # DKIM records for this jurisdiction's own SES domain identities. Email address identities are
    # verified by clicking the link AWS emails to them instead.
    ses = module.ses.ses_details
  }
  description = "DNS records the jurisdiction needs to add for its domain, certificate and email."
}

output "aws_lb_dns_name" {
  value       = var.certificate_validated ? module.alb[0].lb_dns_name : null
  description = "DNS name of the load balancer. Null until certificate_validated is true."
}

output "sms_phone_number" {
  value       = module.sms.sms_phone_number
  description = "Phone number the Bloom API sends SMS from. Null if SMS is not configured. US numbers must be registered (toll-free verification or 10DLC) before carriers deliver their messages."
}

output "admin_password_secret_arn" {
  value       = module.secretsmanager.admin_password_secret_arn
  description = "Secrets Manager secret holding the initial password of the admin dbseed creates (DBSEED_ADMIN_EMAIL), or null. Read it with: aws secretsmanager get-secret-value --secret-id <arn> --query SecretString --output text"
}
