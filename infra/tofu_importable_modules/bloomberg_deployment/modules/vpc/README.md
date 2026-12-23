# Network design:
#
# One VPC is shared by every jurisdiction in a region. tofu_root_modules/bloomberg_shared creates
# one in each region a spec sheet uses, each with its own non-overlapping /16. Each jurisdiction
# stack looks the VPC and subnets in its region up by tag and creates its own security groups in it
# (modules/security_groups). Jurisdictions are isolated
# from each other by those security groups: every rule between Bloom services references a
# security group, never a CIDR range, so one jurisdiction's tasks can't reach another's database or
# API even though they share subnets. Subnets can't isolate anything on their own because every
# route table in a VPC has a 'local' route to every other subnet.
#
# Provision a private and public subnet for each availability zone in the region. Only load
# balancers and NAT gateways are provisioned in the public subnets, everything else is provisioned
# in the private subnets. The Bloom ECS tasks need access to the internet so they can download their
# docker image and access their dependent services. Access is provided via NAT gateways, one per
# zone (or one for all zones with single_nat_gateway, to save cost outside production). Access to
# AWS services is configured through AWS PrivateLink endpoints so that traffic stays in the AWS
# internal network rather than going over the internet.
#
# The VPC range (a /16 by default, 65,536 addresses) is split into 16 equal blocks, alternating
# private and public, so each subnet is a /20 (4,096 addresses, 4,091 usable [1]). This supports up
# to 8 availability zones; max_availability_zones (default 3) caps how many are used, since each
# zone adds a NAT gateway and a network interface per PrivateLink endpoint. Assuming a base IP of
# 10.0.0.0/16, the subnet ranges will therefore be:
#
# cidr          | zone | type
# --------------|------|--------
# 10.0.0.0/20   |  a   | private
# 10.0.16.0/20  |  a   | public
# 10.0.32.0/20  |  b   | private
# 10.0.48.0/20  |  b   | public
# 10.0.64.0/20  |  c   | private
# 10.0.80.0/20  |  c   | public
# ...
#
# Every running ECS task takes one private address (awsvpc networking), and every RDS instance and
# load balancer takes a few, so the default leaves room for many jurisdictions.
#
# Requesting VPC peerings to existing VPCs is supported (vpc_peerings). This is used in scenarios
# where an existing database exists and will be used to import to the Bloom database. The peering
# connection and routes are shared; which jurisdiction's database accepts traffic from the peer is
# set per jurisdiction with vpc_peering_settings. If this functionality is used, Bloom must be
# deployed into the same region as the existing VPC due to limitations of referencing security
# groups defined in the peered VPC [2].
#
# [1]:
#   From https://aws.amazon.com/vpc/faqs/:
#
#   > Amazon reserves the first four (4) IP addresses and the last one (1) IP address of every
#   > subnet for IP networking purposes. The minimum size of a subnet is a /28 (or 14 IP addresses.)
# [2]:
#   From https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-security-groups.html
#
#   > You can't reference the security group of a peer VPC that's in a different Region.
