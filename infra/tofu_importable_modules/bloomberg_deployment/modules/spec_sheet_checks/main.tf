# Checks across every jurisdiction's spec sheet for things that must be unique in the shared
# account but that no single jurisdiction's plan can see. Pure computation: no resources.
terraform {
  required_version = ">= 1.8"
}

variable "jurisdictions" {
  type = map(object({
    aws_region     = string
    domain_name    = string
    ses_identities = list(string)
  }))
  description = "Every jurisdiction's spec sheet, keyed by jurisdiction name, reduced to the fields checked here."
  nullable    = false
}

variable "shared_ses_identities" {
  type        = list(string)
  description = "SES identities bloomberg_shared creates in every region a jurisdiction uses."
  default     = []
  nullable    = false
}

locals {
  # Each jurisdiction serves <domain_name> and partners.<domain_name> from its own load balancer,
  # so no host name may belong to two jurisdictions (e.g. a.org and partners.a.org).
  hostnames = flatten([
    for j, s in var.jurisdictions : [
      for h in [lower(s.domain_name), "partners.${lower(s.domain_name)}"] : { host = h, owner = j }
    ] if s.domain_name != ""
  ])
  host_owners = { for e in local.hostnames : e.host => e.owner... }

  # An SES identity exists once per region in the account. Creating it from two states fails, and
  # the second state would otherwise delete it on destroy.
  regions = distinct([for s in values(var.jurisdictions) : s.aws_region])
  ses_entries = concat(
    flatten([
      for j, s in var.jurisdictions : [
        for id in s.ses_identities : { key = "${s.aws_region} ${lower(id)}", owner = j }
      ]
    ]),
    flatten([
      for r in local.regions : [
        for id in var.shared_ses_identities : { key = "${r} ${lower(id)}", owner = "_shared (bloomberg_shared)" }
      ]
    ]),
  )
  ses_owners = { for e in local.ses_entries : e.key => e.owner... }
}

output "duplicate_hostnames" {
  value       = { for h, owners in local.host_owners : h => sort(distinct(owners)) if length(distinct(owners)) > 1 }
  description = "Host names claimed by more than one jurisdiction, with the jurisdictions claiming each."
}

output "duplicate_ses_identities" {
  value       = { for k, owners in local.ses_owners : k => sort(distinct(owners)) if length(distinct(owners)) > 1 }
  description = "\"<region> <identity>\" pairs created by more than one state, with who creates each."
}
