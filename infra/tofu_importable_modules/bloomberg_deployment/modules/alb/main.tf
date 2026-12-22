# Create an application load balancer that the partners and public sites can be accessed through.
resource "aws_lb" "bloom" {
  region                     = var.aws_region
  name                       = var.name_prefix
  enable_deletion_protection = var.is_prod

  load_balancer_type = "application"
  internal           = false
  subnets            = var.aws_public_subnet_ids

  idle_timeout               = 60 # seconds
  security_groups            = var.aws_security_group_id
  enable_zonal_shift         = true
  desync_mitigation_mode     = "strictest"
  drop_invalid_header_fields = true
  enable_xff_client_port     = true
  preserve_host_header       = true
  xff_header_processing_mode = "append"
}

