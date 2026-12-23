variable "aws_region" { # TODO move validations into top level module
  type        = string
  description = "Region to deploy AWS resources to"
  validation {
    condition = (
      var.aws_region == "us-east-1" ||
      var.aws_region == "us-east-2" ||
      var.aws_region == "us-west-1" ||
      var.aws_region == "us-west-2"
    )
    error_message = "Must be 'us-east-1', 'us-east-2', 'us-west-1', or 'us-west-2'."
  }
}

variable "name_prefix" {
  type        = string
  description = "Prefix for the names of the resources in this module, e.g. bloom-shared. The jurisdiction stacks look the VPC up by this name."
  nullable    = false
}

variable "vpc_cidr_range" {
  type        = string
  description = "The CIDR range to use for the shared Bloom VPC. Must be a /16 to /22 block in the RFC 1918 private IP space. Every jurisdiction's tasks, load balancer and database get addresses from it, so size it for all of them."
  default     = "10.0.0.0/16"
  nullable    = false
  validation {
    condition = (
      cidrcontains("10.0.0.0/8", var.vpc_cidr_range) ||
      cidrcontains("172.16.0.0/12", var.vpc_cidr_range) ||
      cidrcontains("192.168.0.0/16", var.vpc_cidr_range)
    )
    error_message = "Must be in the RFC 1918 private IP space."
  }
  validation {
    condition = (
      tonumber(split("/", var.vpc_cidr_range)[1]) >= 16 &&
      tonumber(split("/", var.vpc_cidr_range)[1]) <= 22
    )
    error_message = "Must be a /16 to /22 (AWS allows at most a /16 per VPC CIDR block)."
  }
}

variable "max_availability_zones" {
  type        = number
  description = "Use at most this many availability zones in the region (the first ones alphabetically). Each zone adds a NAT gateway and an endpoint network interface per PrivateLink service."
  default     = 3
  nullable    = false
  validation {
    # The subnet layout splits the VPC range into 16 blocks, one private and one public per zone.
    condition     = var.max_availability_zones >= 2 && var.max_availability_zones <= 8
    error_message = "Must be between 2 and 8."
  }
}

variable "single_nat_gateway" {
  type        = bool
  description = "Use one NAT gateway for every availability zone instead of one in each. Cheaper, but if its zone fails, private subnets in every zone lose internet access. Not for production."
  default     = false
  nullable    = false
}

variable "aws_privatelink_services" {
  type        = list(string)
  description = "AWS services to create PrivateLink endpoints for, so traffic from Bloom services to them stays inside the VPC instead of going over the public internet."
  default     = ["secretsmanager", "rds", "data-servicediscovery", "aps-workspaces"]
  nullable    = false
}

variable "vpc_peerings" {
  type = map(object({
    aws_account_number = number
    vpc_id             = string
    allowed_cidr_range = string
  }))
  description = "Existing VPCs to request a peering connection to, keyed by a short name. The private subnets get a route to each allowed_cidr_range. Which Bloom databases accept traffic from the peer is set per jurisdiction (vpc_peering_settings in the jurisdiction stack)."
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for p in values(var.vpc_peerings) :
      p.aws_account_number != 0 && p.vpc_id != "" && p.allowed_cidr_range != ""
    ])
    error_message = "All fields of each vpc_peerings entry must be set to non-empty values."
  }

  validation {
    condition = alltrue([
      for p in values(var.vpc_peerings) : (
        cidrcontains("10.0.0.0/8", p.allowed_cidr_range) ||
        cidrcontains("172.16.0.0/12", p.allowed_cidr_range) ||
        cidrcontains("192.168.0.0/16", p.allowed_cidr_range)
      )
    ])
    error_message = "CIDR range in peered VPC must be in the RFC 1918 private IP space."
  }
}
