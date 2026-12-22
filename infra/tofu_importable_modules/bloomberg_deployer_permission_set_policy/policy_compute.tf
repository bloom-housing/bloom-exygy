# ECS cluster, services, task definitions, task roles and log groups.
data "aws_iam_policy_document" "compute" {
  statement {
    # For some reason the task APIs operate on the * resouce and don't support targeting the
    # resource directly in the IAM policy.
    actions = [
      "iam:CreateServiceLinkedRole",
      "iam:DeleteServiceLinkedRole",
      "ecs:DeregisterTaskDefinition",
      "ecs:DescribeTaskDefinition",
    ]
    resources = ["*"]
  }
  statement {
    # Configure the Bloom ECS cluster.
    actions = [
      "application-autoscaling:RegisterScalableTarget",
      "application-autoscaling:ListTagsForResource",
      "application-autoscaling:DeregisterScalableTarget",
      "application-autoscaling:PutScalingPolicy",
      "application-autoscaling:DeleteScalingPolicy",
      "ecs:CreateCluster",
      "ecs:CreateService",
      "ecs:DeleteCluster",
      "ecs:DeleteService",
      "ecs:DescribeClusters",
      "ecs:DescribeServiceDeployments",
      "ecs:DescribeServices",
      "ecs:DescribeTasks",
      "ecs:ListServiceDeployments",
      "ecs:ListTagsForResource",
      "ecs:RegisterTaskDefinition",
      "ecs:UpdateCluster",
      "ecs:UpdateService",
      "logs:CreateLogGroup",
      "logs:DeleteLogGroup",
      "logs:DescribeLogGroups",
      "logs:ListTagsForResource",
      "logs:PutRetentionPolicy",
      "servicediscovery:CreatePrivateDnsNamespace",
      "servicediscovery:CreateHttpNamespace",
      "servicediscovery:DeleteNamespace",
      "servicediscovery:GetNamespace",
      "servicediscovery:GetOperation",
      "servicediscovery:ListTagsForResource",
      "servicediscovery:TagResource",
      "servicediscovery:UntagResource",
      "servicediscovery:CreateService",
      "servicediscovery:DeleteService",
      "application-autoscaling:TagResource",
      "application-autoscaling:UntagResource",
      "ecs:TagResource",
      "ecs:UntagResource",
      "logs:TagResource",
      "logs:UntagResource",
    ]
    # bloom* matches both the single-deployment cluster ("bloom") and the per-jurisdiction clusters
    # ("bloom-<jurisdiction>") that share one account.
    resources = [
      "arn:aws:ecs:${local.any_region_account}:cluster/bloom*",
      "arn:aws:ecs:${local.any_region_account}:service-deployment/bloom*/bloom-*",
      "arn:aws:ecs:${local.any_region_account}:service/bloom*/bloom-*",
      "arn:aws:ecs:${local.any_region_account}:task-definition/bloom-*",
      "arn:aws:ecs:${local.any_region_account}:task/bloom*/*",
      "arn:aws:logs:${local.any_region_account}:log-group::log-stream:",
      "arn:aws:logs:${local.any_region_account}:log-group:bloom-*",
      "arn:aws:servicediscovery:${local.any_region_account}:*/*",
      "arn:aws:application-autoscaling:${local.any_region_account}:scalable-target/*"
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Task and execution roles for the Bloom ECS services. IAM is global, so unlike the regional
    # statements this one has no aws:RequestedRegion condition.
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:DeleteRolePolicy",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
      "iam:ListRolePolicies",
      "iam:PassRole",
      "iam:PutRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
    ]
    resources = ["arn:aws:iam::${var.bloom_deployment_aws_account_number}:role/bloom-*"]
  }
  statement {
    # Only allow triggering one-off runs of the dbinit and dbseed tasks. Matches bloom-dbinit and
    # bloom-<jurisdiction>-dbinit.
    actions = [
      "ecs:RunTask",
    ]
    resources = [
      "arn:aws:ecs:${local.any_region_account}:task-definition/bloom-*dbinit:*",
      "arn:aws:ecs:${local.any_region_account}:task-definition/bloom-*dbseed:*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
}
