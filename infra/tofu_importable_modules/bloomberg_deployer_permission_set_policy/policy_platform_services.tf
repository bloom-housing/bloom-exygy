# Messaging (SMS, SES), monitoring (Prometheus, Grafana, CloudTrail) and the SSO registration
# Grafana needs.
data "aws_iam_policy_document" "platform_services" {
  statement {
    # Allow managing the Pinpoint SMS Voice V2 phone number used for SMS functionality.
    actions = [
      "sms-voice:ListTagsForResource",
      "sms-voice:ReleasePhoneNumber",
      "sms-voice:RequestPhoneNumber",
      "sms-voice:TagResource",
      "sms-voice:UntagResource",
      "sms-voice:UpdatePhoneNumber",
    ]
    resources = ["arn:aws:sms-voice:${local.any_region_account}:phone-number/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow creating SES identities.
    actions = [
      "ses:CreateEmailIdentity",
      "ses:DeleteEmailIdentity",
      "ses:GetEmailIdentity",
      "ses:ListTagsForResource",
      "ses:TagResource",
      "ses:UntagResource",
    ]
    resources = ["arn:aws:ses:${local.any_region_account}:identity/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow creating Prometheus workspace.
    actions = [
      "aps:CreateWorkspace",
      "aps:DeleteWorkspace",
      "aps:DescribeLoggingConfiguration",
      "aps:DescribeWorkspace",
      "aps:ListTagsForResource",
      "aps:ListWorkspaces", # Jurisdiction stacks look up the central workspace by its alias.
      "aps:TagResource",
      "aps:UntagResource",
    ]
    resources = [
      "arn:aws:aps:${local.any_region_account}:/workspaces", # For aps:CreateWorkspace
      "arn:aws:aps:${local.any_region_account}:workspace/*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow creating Grafana workspace.
    actions = [
      "grafana:CreateWorkspace",
      "grafana:CreateWorkspaceServiceAccount",
      "grafana:CreateWorkspaceServiceAccountToken",
      "grafana:DeleteWorkspace",
      "grafana:DeleteWorkspaceServiceAccount",
      "grafana:DeleteWorkspaceServiceAccountToken",
      "grafana:DescribeWorkspace",
      "grafana:DescribeWorkspaceConfiguration",
      "grafana:ListPermissions",
      "grafana:ListWorkspaceServiceAccounts",
      "grafana:ListWorkspaceServiceAccountTokens",
      "grafana:UpdatePermissions",
      "grafana:UpdateWorkspace",
      "grafana:TagResource",
      "grafana:UntagResource",
    ]
    resources = [
      "arn:aws:grafana:${local.any_region_account}:/workspaces*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
  statement {
    # Allow registering Grafana workspace in SSO.
    actions = [
      "sso:AssociateProfile",
      "sso:CreateManagedApplicationInstance",
      "sso:DeleteManagedApplicationInstance",
      "sso:DescribeRegisteredRegions",
      "sso:DisassociateProfile",
    ]
    resources = [
      "*",
    ]
  }
  statement {
    # Allow creating cloudtrail logs.
    actions = [
      "cloudtrail:CreateEventDataStore",
      "cloudtrail:DeleteEventDataStore",
      "cloudtrail:GetEventDataStore",
      "cloudtrail:ListTags",
      "cloudtrail:AddTags",
      "cloudtrail:RemoveTags",
    ]
    resources = [
      "arn:aws:cloudtrail:${local.any_region_account}:eventdatastore/*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = local.regions
    }
  }
}
