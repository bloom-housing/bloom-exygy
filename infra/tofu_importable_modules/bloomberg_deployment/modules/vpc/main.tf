locals {
  # Each zone costs a NAT gateway and an endpoint network interface per PrivateLink service, so
  # only use the first max_availability_zones (us-east-1 has 6).
  zones = slice(
    sort(data.aws_availability_zones.zones.names), 0,
    min(var.max_availability_zones, length(data.aws_availability_zones.zones.names))
  )

  # Split the VPC range into 16 equal blocks and alternate private/public, so a /16 VPC gets /20
  # subnets and a /22 VPC gets /26 subnets. 16 blocks support up to 8 availability zones.
  newbits = 4

  # Take even index ranges.
  private_subnets = zipmap(
    local.zones,
    [for i in range(0, (length(local.zones) * 2) - 1, 2) : cidrsubnet(var.vpc_cidr_range, local.newbits, i)]
  )
  # Take odd index ranges.
  public_subnets = zipmap(
    local.zones,
    [for i in range(1, length(local.zones) * 2, 2) : cidrsubnet(var.vpc_cidr_range, local.newbits, i)]
  )

  # Zones that get a NAT gateway.
  nat_zones = var.single_nat_gateway ? slice(local.zones, 0, 1) : local.zones

  # One route per (peering, private subnet).
  peering_routes = merge([
    for peer_key, peer in var.vpc_peerings : {
      for zone, _ in local.private_subnets : "${peer_key}_${zone}" => {
        peer_key   = peer_key
        zone       = zone
        cidr_range = peer.allowed_cidr_range
      }
    }
  ]...)
}

data "aws_availability_zones" "zones" {
  region = var.aws_region
  state  = "available"

  # Skip Local Zones and Wavelength Zones, which need opting in.
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }

  lifecycle {
    postcondition {
      # RDS subnet groups and load balancers need subnets in at least two zones.
      condition     = length(self.names) >= 2
      error_message = "Bloom needs at least two availability zones in ${var.aws_region}."
    }
  }
}

resource "aws_vpc" "bloom" {
  region               = var.aws_region
  cidr_block           = var.vpc_cidr_range
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = {
    Name = var.name_prefix
  }
}

# Set up the VPC peering connections if specified.
resource "aws_vpc_peering_connection" "to_existing_vpc" {
  for_each = var.vpc_peerings

  region = var.aws_region
  vpc_id = aws_vpc.bloom.id

  peer_owner_id = each.value.aws_account_number
  peer_vpc_id   = each.value.vpc_id

  tags = {
    Name = "${var.name_prefix}-to-${each.key}"
  }
}

data "aws_vpc_peering_connection" "to_existing_vpc" {
  # No region argument: on this data source "region" is the peer's region, not where to look.
  # It's read in the provider's default region, so peerings only work in that region for now.
  for_each = var.vpc_peerings
  vpc_id   = aws_vpc.bloom.id
  id       = aws_vpc_peering_connection.to_existing_vpc[each.key].id
  lifecycle {
    postcondition {
      condition     = self.status == "active"
      error_message = "VPC peering not accepted. Skipping creation of dependent resources."
    }
  }
}

# What makes a AWS subnet public is a direct route to the internet. This is controlled through the
# route tables attached to each subnet. By default each route table has a 'local' route for cidr
# ranges used by the VPC. Add 'catch-all' route for 0.0.0.0/0 that routes to the VPC internet
# gateway.
resource "aws_internet_gateway" "bloom" {
  region = var.aws_region
  vpc_id = aws_vpc.bloom.id
}

resource "aws_subnet" "public" {
  for_each                = local.public_subnets
  region                  = var.aws_region
  vpc_id                  = aws_vpc.bloom.id
  availability_zone       = each.key
  cidr_block              = each.value
  map_public_ip_on_launch = false
  tags = {
    Name = "${var.name_prefix}-public-${each.key}"
    Tier = "public"
  }
}

resource "aws_route_table" "public" {
  region = var.aws_region
  vpc_id = aws_vpc.bloom.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.bloom.id
  }
  tags = {
    Name = "${var.name_prefix}-public"
  }
}

resource "aws_route_table_association" "public_subnet" {
  for_each       = aws_subnet.public
  region         = var.aws_region
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# ECS tasks in the private subnets still need access to the internet. This is provided by a NAT
# gateway. A NAT gateway is a zonal resource so provision one in each availability zone, unless
# single_nat_gateway is set. Each private subnet needs a route table with a similar 'catch-all'
# route, but instead of going to the VPC internet gateway, it goes to the NAT gateway in the zone (or
# to the only one).
resource "aws_eip" "nat" {
  for_each = toset(local.nat_zones)
  region   = var.aws_region
  domain   = "vpc"
  tags = {
    Name = "${var.name_prefix}-nat-${each.key}"
  }
}

resource "aws_nat_gateway" "bloom" {
  for_each          = toset(local.nat_zones)
  region            = var.aws_region
  connectivity_type = "public"
  subnet_id         = aws_subnet.public[each.key].id
  allocation_id     = aws_eip.nat[each.key].id
  tags = {
    Name = "${var.name_prefix}-nat-${each.key}"
  }
}

# Create private subnets.
resource "aws_subnet" "private" {
  for_each                = local.private_subnets
  region                  = var.aws_region
  vpc_id                  = aws_vpc.bloom.id
  availability_zone       = each.key
  cidr_block              = each.value
  map_public_ip_on_launch = false
  tags = {
    Name = "${var.name_prefix}-private-${each.key}"
    Tier = "private"
  }
}

resource "aws_route_table" "private" {
  for_each = aws_subnet.private
  region   = var.aws_region
  vpc_id   = aws_vpc.bloom.id
  tags = {
    Name = "${var.name_prefix}-private-${each.key}"
  }
}

resource "aws_route_table_association" "private_subnet" {
  for_each       = aws_subnet.private
  region         = var.aws_region
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private[each.key].id
}

resource "aws_route" "private_nat" {
  for_each               = aws_subnet.private
  region                 = var.aws_region
  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.bloom[var.single_nat_gateway ? local.nat_zones[0] : each.key].id
}

resource "aws_route" "vpc_peer" {
  for_each                  = local.peering_routes
  region                    = var.aws_region
  route_table_id            = aws_route_table.private[each.value.zone].id
  destination_cidr_block    = each.value.cidr_range
  vpc_peering_connection_id = aws_vpc_peering_connection.to_existing_vpc[each.value.peer_key].id
}

# Each jurisdiction's security_groups module adds the ingress rules that let its own security
# groups reach these endpoints, so these groups start with no rules.
resource "aws_security_group" "aws_privatelink_services" {
  for_each    = toset(var.aws_privatelink_services)
  region      = var.aws_region
  vpc_id      = aws_vpc.bloom.id
  name        = "${var.name_prefix}-${each.key}-privatelink-endpoint"
  description = "Rules for ${each.key} vpc PrivateLink endpoint"
  tags = {
    Name = "${var.name_prefix}-${each.key}-privatelink-endpoint"
  }
}
