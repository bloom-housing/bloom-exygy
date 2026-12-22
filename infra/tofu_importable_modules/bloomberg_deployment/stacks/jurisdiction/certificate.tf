# TLS certificate for this jurisdiction's own domain, in its own region (a load balancer can only
# use a certificate from its region).
#
# Onboarding a jurisdiction is two applies:
#   1. With certificate_validated: false (the default), apply. This requests the certificate and
#      creates everything except the load balancer and the two websites. The dns_records output
#      lists the validation records the client adds in their DNS.
#   2. Once AWS shows the certificate as ISSUED, set certificate_validated: true in the spec sheet
#      and apply again. dns_records then also lists where to point the domain.
resource "aws_acm_certificate" "bloom" {
  region            = var.aws_region
  validation_method = "DNS"
  domain_name       = var.domain_name
  subject_alternative_names = [
    "partners.${var.domain_name}"
  ]

  tags = {
    Name = local.name_prefix
  }

  lifecycle {
    create_before_destroy = true
  }
}
