# ============================================================
# Module: ssm-baseline - Systems Manager Session Manager and Parameter Store
# ============================================================
# * Session Manager preferences: browser and CLI shell access with no bastion host, no inbound ports and no SSH keys.
#   Every session is streamed to a CloudWatch log group, ends after an idle timeout and never runs as a fixed OS user.
# * Instance role and profile: attach the profile to EC2 instances in this account so they register as managed nodes.
# * Default Host Management Configuration (optional): registers instances without any instance profile.
# * Parameter Store: non-secret Landing Zone configuration (Regions, VPC and subnet IDs, log bucket names) that
#   workloads in this account read at deploy time instead of hard-coding it. Standard tier is free.
# Private subnets without NAT need the ssm, ssmmessages and ec2messages interface endpoints: add them to
# var.interface_endpoints (billed per AZ per hour). Sharing parameters with other accounts needs the Advanced tier
# (billed per parameter) plus RAM; this module stays on the free Standard tier.
# Region check: AWS Systems Manager is listed for af-south-1 and eu-west-1
# (docs.aws.amazon.com/general/latest/gr/ssm.html, checked 2026-11-26), so no Ireland alias is used.
# ============================================================

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  prefix = "${var.organization_name}-${var.environment}"
  base   = "/${var.organization_name}/${var.environment}"
}

# ---- Session log group -------------------------------------
resource "aws_cloudwatch_log_group" "sessions" {
  name              = "/aws/ssm/session-manager/${local.prefix}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.log_kms_key_arn

  tags = { Name = "${local.prefix}-session-logs" }
}

# ---- Session Manager preferences ---------------------------
# "SSM-SessionManagerRunShell" is the document Session Manager uses when no document is named. If the console already
# created it, import it first:
#   terraform import 'module.ssm_baseline[0].aws_ssm_document.session_preferences' SSM-SessionManagerRunShell
resource "aws_ssm_document" "session_preferences" {
  name            = "SSM-SessionManagerRunShell"
  document_type   = "Session"
  document_format = "JSON"

  content = jsonencode({
    schemaVersion = "1.0"
    description   = "Landing Zone Session Manager preferences: logged, time-limited, no fixed OS user."
    sessionType   = "Standard_Stream"
    inputs = {
      s3BucketName                = ""
      s3KeyPrefix                 = ""
      s3EncryptionEnabled         = true
      cloudWatchLogGroupName      = aws_cloudwatch_log_group.sessions.name
      cloudWatchEncryptionEnabled = var.log_kms_key_arn != null
      cloudWatchStreamingEnabled  = true
      kmsKeyId                    = ""
      runAsEnabled                = false
      runAsDefaultUser            = ""
      idleSessionTimeout          = tostring(var.idle_session_timeout_minutes)
      maxSessionDuration          = ""
      shellProfile = {
        windows = ""
        linux   = ""
      }
    }
  })

  tags = { Name = "${local.prefix}-session-preferences" }
}

# ---- Instance role and profile -----------------------------
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "managed_instance" {
  name               = "${local.prefix}-ssm-managed-instance"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json

  tags = { Name = "${local.prefix}-ssm-managed-instance" }
}

resource "aws_iam_role_policy_attachment" "managed_instance_core" {
  role       = aws_iam_role.managed_instance.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "session_logging" {
  statement {
    sid       = "WriteSessionLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.sessions.arn}:*"]
  }

  statement {
    sid       = "FindSessionLogGroup"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"]
  }

  dynamic "statement" {
    for_each = var.log_kms_key_arn == null ? [] : [1]
    content {
      sid       = "UseSessionLogKey"
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = [var.log_kms_key_arn]
    }
  }
}

resource "aws_iam_role_policy" "session_logging" {
  name   = "session-logging"
  role   = aws_iam_role.managed_instance.id
  policy = data.aws_iam_policy_document.session_logging.json
}

resource "aws_iam_instance_profile" "managed_instance" {
  name = "${local.prefix}-ssm-managed-instance"
  role = aws_iam_role.managed_instance.name
}

# ---- Default Host Management Configuration (optional) ------
data "aws_iam_policy_document" "ssm_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ssm.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "default_host_management" {
  count = var.enable_default_host_management ? 1 : 0

  name               = "AWSSystemsManagerDefaultEC2InstanceManagementRole"
  path               = "/service-role/"
  assume_role_policy = data.aws_iam_policy_document.ssm_assume.json

  tags = { Name = "${local.prefix}-default-host-management" }
}

resource "aws_iam_role_policy_attachment" "default_host_management" {
  count = var.enable_default_host_management ? 1 : 0

  role       = aws_iam_role.default_host_management[0].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedEC2InstanceDefaultPolicy"
}

resource "aws_ssm_service_setting" "default_host_management" {
  count = var.enable_default_host_management ? 1 : 0

  setting_id    = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:servicesetting/ssm/managed-instance/default-ec2-instance-management-role"
  setting_value = "service-role/${aws_iam_role.default_host_management[0].name}"

  depends_on = [aws_iam_role_policy_attachment.default_host_management]
}

# ---- Parameter Store: central configuration ----------------
resource "aws_ssm_parameter" "config" {
  for_each = var.parameters

  name        = "${local.base}/${each.key}"
  type        = each.value.type
  value       = each.value.value
  description = each.value.description
  tier        = "Standard"

  tags = { Name = "${local.base}/${each.key}" }
}
