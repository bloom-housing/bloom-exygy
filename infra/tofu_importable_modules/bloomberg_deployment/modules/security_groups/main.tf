# Security groups for one jurisdiction's Bloom services, in the VPC shared by every jurisdiction
# (see modules/vpc/README.md). These groups are what keep jurisdictions apart, so every rule
# between Bloom services references another of this jurisdiction's groups, never a CIDR range. The
# only CIDR rules are internet -> load balancer and outbound HTTPS through the NAT gateways.
locals {
  aws_privatelink_users = flatten([
    for sg, config in local.bloom_security_groups : [
      for aws_service in config.egress == null ? [] : config.egress.privatelink_services : {
        aws_service = aws_service
        bloom_sg    = sg
      }
    ]
  ])

  # List of security groups to create for the Bloom services.
  bloom_security_groups = merge({
    "db" : {
      ingress = {
        internet    = false
        vpc_peering = var.vpc_peering_settings != null
        port        = 5432
      }
      egress = null
    }
    "dbinit" : {
      ingress = null
      egress = {
        privatelink_services = ["secretsmanager"] # to read DB master user secret.
        nat                  = true               # to download container image from GitHub.
        security_groups      = ["db"]
      }
    }
    "lb" : {
      ingress = {
        internet    = true
        vpc_peering = false
        port        = 443
      }
      egress = {
        privatelink_services = []
        nat                  = false
        security_groups      = ["site-partners", "site-public"]
      }
    }
    "api" : {
      ingress = {
        internet    = false
        vpc_peering = false
        port        = 3100
      }
      egress = {
        privatelink_services = [
          "secretsmanager", # to read JWT signing key and Google Translate key.
          "rds",            # to generate an auth token for bloom_api DB user.
          "aps-workspaces", # to write metrics.
        ]
        nat             = true                  # to download container image from GitHub.
        security_groups = ["db", "site-public"] # site-public: to ask it to rebuild an edited page.
      }
    }
    "site-partners" : {
      ingress = {
        internet    = false
        vpc_peering = false
        port        = 3001
      }
      egress = {
        privatelink_services = [
          "secretsmanager", # to read Mapbox API key
          "aps-workspaces"  # to write metrics.
        ]
        nat             = true # to download container image from GitHub.
        security_groups = ["api"]
      }
    }
    "site-public" : {
      ingress = {
        internet    = false
        vpc_peering = false
        port        = 3000
      }
      egress = {
        privatelink_services = [
          "secretsmanager", # to read Mapbox API key
          "aps-workspaces"  # to write metrics.
        ]
        nat             = true # to download container image from GitHub.
        security_groups = ["api"]
      }
    }
    "cloudshell" : {
      ingress = null
      egress = {
        privatelink_services = ["rds", "data-servicediscovery"] # see infra/aws_deployment_guide/7_operations_playbook.md for the APIs used.
        nat                  = false
        security_groups      = ["api", "db"]
      }
    }
    }, var.bloom_dbseed_image == "" ? {} : {
    "dbseed" : {
      ingress = null
      egress = {
        privatelink_services = [
          "rds",            # to generate an auth token for bloom_api DB user.
          "secretsmanager", # to read the first admin's password.
        ]
        nat             = true # to download container image from GitHub.
        security_groups = ["db"]
      }
    }
  })
  bloom_users = flatten([
    for sg, config in local.bloom_security_groups : [
      for to_sg in config.egress == null ? [] : config.egress.security_groups : {
        from = sg
        to   = to_sg
      }
    ]
  ])
}

# Security group names must be unique within a VPC, and every jurisdiction shares one VPC, so the
# names carry the jurisdiction prefix.
resource "aws_security_group" "bloom" {
  for_each    = local.bloom_security_groups
  region      = var.aws_region
  vpc_id      = var.aws_vpc_id
  name        = "${var.name_prefix}-${each.key}"
  description = "Rules for Bloom ${each.key}."
  tags = {
    Name = "${var.name_prefix}-${each.key}"
  }
}

# The PrivateLink endpoint security groups belong to the shared VPC; this jurisdiction only adds
# rules letting its own groups in.
resource "aws_vpc_security_group_ingress_rule" "aws_privatelink" {
  for_each = {
    for u in local.aws_privatelink_users : "${u.bloom_sg}_to_${u.aws_service}" => u
  }
  region                       = var.aws_region
  security_group_id            = var.aws_privatelink_security_group_ids[each.value.aws_service]
  referenced_security_group_id = aws_security_group.bloom[each.value.bloom_sg].id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags = {
    Name = "${var.name_prefix}-${each.value.bloom_sg}-allow"
  }
}

resource "aws_vpc_security_group_egress_rule" "aws_privatelink" {
  for_each = {
    for u in local.aws_privatelink_users : "${u.bloom_sg}_to_${u.aws_service}" => u
  }
  region                       = var.aws_region
  security_group_id            = aws_security_group.bloom[each.value.bloom_sg].id
  referenced_security_group_id = var.aws_privatelink_security_group_ids[each.value.aws_service]
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags = {
    Name = "${each.value.aws_service}-allow"
  }
}

resource "aws_vpc_security_group_ingress_rule" "from_internet" {
  for_each          = { for sg, config in local.bloom_security_groups : sg => config if config.ingress != null && config.ingress.internet }
  region            = var.aws_region
  security_group_id = aws_security_group.bloom[each.key].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value.ingress.port
  to_port           = each.value.ingress.port
  tags = {
    Name = "internet-allow"
  }
}

resource "aws_vpc_security_group_ingress_rule" "from_vpc_peering" {
  for_each                     = { for sg, config in local.bloom_security_groups : sg => config if config.ingress != null && config.ingress.vpc_peering }
  region                       = var.aws_region
  security_group_id            = aws_security_group.bloom[each.key].id
  referenced_security_group_id = "${var.vpc_peering_settings.aws_account_number}/${var.vpc_peering_settings.allowed_security_group_id}"
  ip_protocol                  = "tcp"
  from_port                    = each.value.ingress.port
  to_port                      = each.value.ingress.port
  tags = {
    Name = "vpc-peering-allow"
  }
}

resource "aws_vpc_security_group_ingress_rule" "bloom" {
  for_each = {
    for u in local.bloom_users : "${u.from}_to_${u.to}" => u
  }
  region                       = var.aws_region
  security_group_id            = aws_security_group.bloom[each.value.to].id
  referenced_security_group_id = aws_security_group.bloom[each.value.from].id
  ip_protocol                  = "tcp"
  from_port                    = local.bloom_security_groups[each.value.to].ingress.port
  to_port                      = local.bloom_security_groups[each.value.to].ingress.port
  tags = {
    Name = "${each.value.from}-allow"
  }
}

resource "aws_vpc_security_group_egress_rule" "bloom" {
  for_each = {
    for u in local.bloom_users : "${u.from}_to_${u.to}" => u
  }
  region                       = var.aws_region
  security_group_id            = aws_security_group.bloom[each.value.from].id
  referenced_security_group_id = aws_security_group.bloom[each.value.to].id
  ip_protocol                  = "tcp"
  from_port                    = local.bloom_security_groups[each.value.to].ingress.port
  to_port                      = local.bloom_security_groups[each.value.to].ingress.port
  tags = {
    Name = "${each.value.to}-allow"
  }
}

resource "aws_vpc_security_group_egress_rule" "to_nat" {
  for_each          = toset([for sg, config in local.bloom_security_groups : sg if config.egress != null && config.egress.nat])
  region            = var.aws_region
  security_group_id = aws_security_group.bloom[each.key].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags = {
    Name = "nat-allow"
  }
}
