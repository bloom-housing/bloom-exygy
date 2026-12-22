
locals {
  # The API and sites' collector sidecars write to the central Prometheus workspace
  # (bloomberg_shared), which may be in another region.
  remote_write_statements = var.aws_prometheus_workspace_arn == null ? [] : [{
    Action   = "aps:RemoteWrite"
    Effect   = "Allow"
    Resource = var.aws_prometheus_workspace_arn
  }]

  roles = merge({
    "dbinit" = {
      task_execution_policy_extra_statements = [
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = one([for s in var.aws_db_master_user_secret : s.secret_arn if s.secret_status == "active"])
        },
      ]
      container_policy = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Action   = "*"
          Effect   = "Deny"
          Resource = "*"
        }]
      })
    }
    "api" = {
      task_execution_policy_extra_statements = [
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = var.secretsmanager_api_jwt_signing_key_arn
        },
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = var.secretsmanager_google_translate_api_key_arn
        },
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = var.secretsmanager_public_site_revalidate_secret_arn
        }
      ]
      # Every jurisdiction shares the account, so the API may only send from this jurisdiction's
      # own SES identities (plus the shared ones) and its own phone number.
      container_policy = jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          [
            {
              Action   = "rds-db:connect"
              Effect   = "Allow"
              Resource = "arn:aws:rds-db:${var.aws_region}:${var.aws_account_number}:dbuser:${var.aws_db_instance_id}/bloom_api"
            },
          ],
          local.remote_write_statements,
          length(var.ses_identity_arns) == 0 ? [] : [{
            Action   = "ses:SendEmail"
            Effect   = "Allow"
            Resource = sort(var.ses_identity_arns)
          }],
          var.sms_phone_number_arn == null ? [] : [{
            Action   = "sms-voice:SendTextMessage"
            Effect   = "Allow"
            Resource = var.sms_phone_number_arn
          }],
        )
      })
    }
    "site-partners" = {
      task_execution_policy_extra_statements = [
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = var.secretsmanager_mapbox_api_key_arn
        }
      ]
      container_policy = length(local.remote_write_statements) == 0 ? null : jsonencode({
        Version   = "2012-10-17"
        Statement = local.remote_write_statements
      })
    }
    "site-public" = {
      task_execution_policy_extra_statements = [
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = var.secretsmanager_mapbox_api_key_arn
        },
        {
          Action   = "secretsmanager:GetSecretValue"
          Effect   = "Allow"
          Resource = var.secretsmanager_public_site_revalidate_secret_arn
        }
      ]
      container_policy = length(local.remote_write_statements) == 0 ? null : jsonencode({
        Version   = "2012-10-17"
        Statement = local.remote_write_statements
      })
    }
    }, var.bloom_dbseed_image == "" ? {} : {
    "dbseed" = {
      task_execution_policy_extra_statements = var.secretsmanager_admin_password_arn == null ? [] : [{
        Action   = "secretsmanager:GetSecretValue"
        Effect   = "Allow"
        Resource = var.secretsmanager_admin_password_arn
      }]
      container_policy = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Action   = "rds-db:connect"
          Effect   = "Allow"
          Resource = "arn:aws:rds-db:${var.aws_region}:${var.aws_account_number}:dbuser:${var.aws_db_instance_id}/bloom_api"
        }]
      })
    }
  })
}

# Create roles for the ECS task executor and the tasks.
resource "aws_iam_role" "bloom_ecs" {
  for_each    = local.roles
  name        = "${var.name_prefix}-${each.key}-ecs"
  description = "Role the ECS service uses when launching Bloom ${each.key} tasks."
  # https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-iam-roles.html#create_task_iam_policy_and_role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Condition = {
        ArnLike = {
          "aws:SourceArn" = "arn:aws:ecs:${var.aws_region}:${var.aws_account_number}:*"
        }
        StringEquals = {
          "aws:SourceAccount" = var.aws_account_number
        }
      }
    }]
  })
}

resource "aws_iam_role" "bloom_container" {
  for_each    = local.roles
  name        = "${var.name_prefix}-${each.key}-container"
  description = "Role the Bloom ${each.key} container runs as."
  # https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-iam-roles.html#create_task_iam_policy_and_role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Condition = {
        ArnLike = {
          "aws:SourceArn" = "arn:aws:ecs:${var.aws_region}:${var.aws_account_number}:*"
        }
        StringEquals = {
          "aws:SourceAccount" = var.aws_account_number
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "bloom_ecs" {
  for_each = local.roles
  name     = "${var.name_prefix}-${each.key}-ecs"
  role     = aws_iam_role.bloom_ecs[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Action = [
            "logs:CreateLogStream",
            "logs:PutLogEvents",
          ]
          Effect   = "Allow"
          Resource = "${aws_cloudwatch_log_group.task_logs["bloom-${each.key}"].arn}:log-stream:*"
        },
      ],
      each.value.task_execution_policy_extra_statements
    )
  })
}

resource "aws_iam_role_policy" "bloom_container" {
  # The sites' containers only need a policy to send metrics.
  for_each = { for k, v in local.roles : k => v if v.container_policy != null }
  name     = "${var.name_prefix}-${each.key}-container"
  role     = aws_iam_role.bloom_container[each.key].id
  policy   = each.value.container_policy
}
