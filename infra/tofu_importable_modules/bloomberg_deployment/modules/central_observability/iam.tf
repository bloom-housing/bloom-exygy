resource "aws_iam_role" "bloom_grafana" {
  name        = "${var.name_prefix}-grafana"
  description = "Role the Bloom managed Grafana workspace uses."
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "grafana.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy" "bloom_grafana" {
  name = "${var.name_prefix}-grafana"
  role = aws_iam_role.bloom_grafana.id
  # From the 'Amazon Managed Service for Prometheus' and 'CloudWatch' sections in
  # https://docs.aws.amazon.com/grafana/latest/userguide/AMG-manage-permissions.html. CloudWatch
  # metrics are read in every region jurisdictions run in.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "aps:ListWorkspaces",
          "aps:DescribeWorkspace",
          "aps:QueryMetrics",
          "aps:GetLabels",
          "aps:GetSeries",
          "aps:GetMetricMetadata",
        ]
        Effect = "Allow"
        Resource = [
          "arn:aws:aps:${var.aws_region}:${var.aws_account_number}:/workspaces", # for the ListWorkspaces permission.
          aws_prometheus_workspace.bloom.arn,
        ]
      },
      {
        # These CloudWatch actions don't support resource-level permissions.
        Action = [
          "cloudwatch:DescribeAlarmsForMetric",
          "cloudwatch:DescribeAlarmHistory",
          "cloudwatch:DescribeAlarms",
          "cloudwatch:ListMetrics",
          "cloudwatch:GetMetricData",
          "cloudwatch:GetInsightRuleReport",
          "ec2:DescribeRegions",
          "tag:GetResources",
        ]
        Effect   = "Allow"
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = var.cloudwatch_regions }
        }
      },
    ]
  })
}
