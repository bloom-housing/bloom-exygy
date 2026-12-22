output "aws_vpc_id" {
  value = aws_vpc.bloom.id
}

output "aws_private_subnet_ids" {
  value = [for v in aws_subnet.private : v.id]
}

output "aws_public_subnet_ids" {
  value = [for v in aws_subnet.public : v.id]
}

output "aws_privatelink_security_group_ids" {
  value       = { for key, sg in aws_security_group.aws_privatelink_services : key => sg.id }
  description = "Security group of each PrivateLink endpoint, keyed by AWS service name."
}

output "aws_vpc_service_endpoints" {
  value = { for key, sv in aws_vpc_endpoint.aws_services : key => sv }
}

output "aws_nat_gateway_public_ips" {
  value       = [for v in aws_eip.nat : v.public_ip]
  description = "Outbound internet traffic from every jurisdiction comes from these addresses."
}
