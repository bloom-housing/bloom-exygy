output "aws_security_groups" {
  value = { for key, sg in aws_security_group.bloom : key => sg.id }
}

output "aws_privatelink_rules" {
  value       = { for key, rule in aws_vpc_security_group_ingress_rule.aws_privatelink : key => rule.id }
  description = "Rules letting this jurisdiction reach the shared PrivateLink endpoints. Depend on this before starting tasks that call AWS APIs."
}
