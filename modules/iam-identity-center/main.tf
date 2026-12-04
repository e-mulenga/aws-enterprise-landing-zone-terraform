# ============================================================
# Module: iam-identity-center — AWS IAM Identity Center (SSO)
# ============================================================

data "aws_ssoadmin_instances" "this" {}

locals {
  sso_instance_arn  = tolist(data.aws_ssoadmin_instances.this.arns)[0]
  identity_store_id = tolist(data.aws_ssoadmin_instances.this.identity_store_ids)[0]
}

# ---- Permission Sets (persona based) ------------------------
# Personas, not job titles: each set describes what a person does on AWS, so a new team member
# is placed by what they do and the sets stay stable as the organisation and the account count grow.
# Names are fixed because Identity Center creates the role names (AWSReservedSSO_<name>_*) from them.

locals {
  # Calls are limited to the approved Regions; global services are exempt.
  global_service_actions = [
    "iam:*", "organizations:*", "sts:*", "cloudfront:*", "route53:*", "route53domains:*", "support:*",
    "budgets:*", "ce:*", "account:*", "health:*", "trustedadvisor:*", "waf:*", "globalaccelerator:*",
    "billing:*", "cur:*", "pricing:*", "sso:*", "identitystore:*", "tag:*", "resource-explorer-2:*",
  ]

  region_guard = {
    Sid       = "DenyOutsideApprovedRegions"
    Effect    = "Deny"
    NotAction = local.global_service_actions
    Resource  = "*"
    Condition = { StringNotEquals = { "aws:RequestedRegion" = var.approved_regions } }
  }

  protect_security_services = {
    Sid    = "DenyTamperingWithSecurityServices"
    Effect = "Deny"
    Action = [
      "cloudtrail:DeleteTrail", "cloudtrail:StopLogging", "cloudtrail:UpdateTrail", "cloudtrail:PutEventSelectors",
      "guardduty:DeleteDetector", "guardduty:UpdateDetector", "guardduty:DisassociateFromMasterAccount",
      "securityhub:DisableSecurityHub", "config:StopConfigurationRecorder", "config:DeleteConfigurationRecorder",
    ]
    Resource = "*"
  }
}

# LandingZoneAdmin - full platform administration. Short session; assign to a PIM-managed group.
resource "aws_ssoadmin_permission_set" "landing_zone_admin" {
  name             = "LandingZoneAdmin"
  description      = "Full platform administration - break-glass and Landing Zone owners only."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT2H"

  tags = { Persona = "landing-zone-admin" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "landing_zone_admin" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.landing_zone_admin.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# PlatformEngineer - infrastructure and deployment operations without identity or audit control.
resource "aws_ssoadmin_permission_set" "platform_engineer" {
  name             = "PlatformEngineer"
  description      = "Infrastructure and deployment operations. No IAM user, organisation or audit-trail changes."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT4H"

  tags = { Persona = "platform-engineer" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "platform_engineer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_engineer.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_ssoadmin_permission_set_inline_policy" "platform_engineer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_engineer.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadIdentityAndManageServiceRoles"
        Effect = "Allow"
        Action = [
          "iam:Get*", "iam:List*", "iam:GenerateServiceLastAccessedDetails", "iam:SimulatePrincipalPolicy",
          "iam:CreateServiceLinkedRole", "iam:TagRole", "iam:UntagRole",
        ]
        Resource = "*"
      },
      {
        # Pass only organisation-prefixed roles, and only to the compute and orchestration services.
        Sid      = "PassWorkloadRolesToServices"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::*:role/${var.organization_name}-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = ["ecs-tasks.amazonaws.com", "lambda.amazonaws.com", "states.amazonaws.com", "events.amazonaws.com", "scheduler.amazonaws.com", "codebuild.amazonaws.com"]
          }
        }
      },
      local.protect_security_services,
      {
        Sid      = "DenyIdentityEscalation"
        Effect   = "Deny"
        Action   = ["iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile", "iam:UpdateLoginProfile", "iam:AttachUserPolicy", "iam:PutUserPolicy"]
        Resource = "*"
      },
      local.region_guard,
    ]
  })
}

# SecurityEngineer - security tooling and investigations. Reads everything, works findings, cannot change logging.
resource "aws_ssoadmin_permission_set" "security_engineer" {
  name             = "SecurityEngineer"
  description      = "Security tooling and investigations. Triage findings; no changes to logging or detection configuration."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT4H"

  tags = { Persona = "security-engineer" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "security_engineer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.security_engineer.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/SecurityAudit"
}

resource "aws_ssoadmin_permission_set_inline_policy" "security_engineer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.security_engineer.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "InvestigateAndTriage"
        Effect = "Allow"
        Action = [
          "guardduty:Get*", "guardduty:List*", "guardduty:ArchiveFindings", "guardduty:UnarchiveFindings", "guardduty:UpdateFindingsFeedback",
          "securityhub:Get*", "securityhub:List*", "securityhub:Describe*", "securityhub:BatchUpdateFindings",
          "inspector2:Get*", "inspector2:List*", "inspector2:Describe*",
          "macie2:Get*", "macie2:List*", "macie2:Describe*",
          "access-analyzer:Get*", "access-analyzer:List*", "access-analyzer:ValidatePolicy", "access-analyzer:ApplyArchiveRule",
          "detective:Get*", "detective:List*", "detective:SearchGraph",
          "config:Get*", "config:List*", "config:Describe*", "config:SelectResourceConfig", "config:SelectAggregateResourceConfig",
          "cloudtrail:LookupEvents", "cloudtrail:Get*", "cloudtrail:Describe*", "cloudtrail:List*",
          "logs:StartQuery", "logs:GetQueryResults", "logs:StopQuery", "logs:FilterLogEvents", "logs:GetLogEvents",
          "athena:StartQueryExecution", "athena:GetQueryExecution", "athena:GetQueryResults",
        ]
        Resource = "*"
      },
      local.protect_security_services,
      {
        Sid      = "DenySecretValueAccess"
        Effect   = "Deny"
        Action   = ["secretsmanager:GetSecretValue", "ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
        Resource = "*"
      },
      local.region_guard,
    ]
  })
}

# ReadOnly - audit and reporting.
resource "aws_ssoadmin_permission_set" "read_only" {
  name             = "ReadOnly"
  description      = "Audit and reporting. Read-only; secret values are denied."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"

  tags = { Persona = "read-only" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "read_only" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_ssoadmin_permission_set_inline_policy" "read_only" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "DenySecretValueAccess"
        Effect   = "Deny"
        Action   = ["secretsmanager:GetSecretValue", "ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
        Resource = "*"
      },
    ]
  })
}

# BillingViewer - FinOps and cost analysis. Billing and cost data only; no resource access.
resource "aws_ssoadmin_permission_set" "billing_viewer" {
  name             = "BillingViewer"
  description      = "FinOps and cost analysis. Billing, Cost Explorer, Budgets and optimisation recommendations, read-only."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"

  tags = { Persona = "billing-viewer" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_permission_set_inline_policy" "billing_viewer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.billing_viewer.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadBillingAndCostData"
        Effect = "Allow"
        Action = [
          "billing:Get*", "billing:List*",
          "ce:Get*", "ce:List*", "ce:Describe*",
          "cur:Describe*", "cur:Get*",
          "budgets:ViewBudget", "budgets:Describe*",
          "pricing:*",
          "savingsplans:Describe*", "savingsplans:List*",
          "compute-optimizer:Get*", "compute-optimizer:Describe*",
          "cost-optimization-hub:Get*", "cost-optimization-hub:List*",
          "organizations:Describe*", "organizations:List*",
          "account:GetAccountInformation",
        ]
        Resource = "*"
      },
    ]
  })
}

# ApplicationDeveloper - workload deployment within approved boundaries.
resource "aws_ssoadmin_permission_set" "application_developer" {
  name             = "ApplicationDeveloper"
  description      = "Workload deployment within approved boundaries: approved Regions, no IAM users, no tampering with security services."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"

  tags = { Persona = "application-developer" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_permission_set_inline_policy" "application_developer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.application_developer.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DeployWorkloads"
        Effect = "Allow"
        Action = [
          "ec2:Describe*", "ec2:RunInstances", "ec2:StartInstances", "ec2:StopInstances", "ec2:TerminateInstances",
          "s3:GetObject", "s3:PutObject", "s3:ListBucket",
          "lambda:*", "logs:*", "cloudwatch:*", "sqs:*", "sns:Publish",
          "ecr:GetAuthorizationToken", "ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage",
          "ecs:Describe*", "ecs:List*", "ecs:UpdateService", "ecs:RegisterTaskDefinition",
        ]
        Resource = "*"
      },
      local.protect_security_services,
      {
        Sid      = "DenyIdentityEscalation"
        Effect   = "Deny"
        Action   = ["iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile", "iam:AttachUserPolicy", "iam:PutUserPolicy"]
        Resource = "*"
      },
      local.region_guard,
    ]
  })
}

# ---- Custom Permission Sets ---------------------------------
resource "aws_ssoadmin_permission_set" "custom" {
  for_each = var.custom_permission_sets

  name             = each.key
  description      = each.value.description
  instance_arn     = local.sso_instance_arn
  session_duration = each.value.session_duration

  tags = each.value.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "custom" {
  for_each = {
    for pair in flatten([
      for name, ps in var.custom_permission_sets : [
        for arn in ps.managed_policies : {
          key  = "${name}__${arn}"
          name = name
          arn  = arn
        }
      ]
    ]) : pair.key => pair
  }

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.custom[each.value.name].arn
  managed_policy_arn = each.value.arn
}

resource "aws_ssoadmin_permission_set_inline_policy" "custom" {
  for_each = {
    for name, ps in var.custom_permission_sets : name => ps
    if ps.inline_policy != null
  }

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.custom[each.key].arn
  inline_policy      = each.value.inline_policy
}

# ---- Groups -------------------------------------------------
# With Entra ID, users and groups arrive by SCIM; these built-in groups serve directories managed in
# Identity Center itself. Either way, assignments are made to groups, never to users.
resource "aws_identitystore_group" "cloud_admins" {
  display_name      = var.admin_group_name
  description       = "Landing Zone administrators."
  identity_store_id = local.identity_store_id
}

resource "aws_identitystore_group" "platform_engineers" {
  display_name      = "PlatformEngineers"
  description       = "Infrastructure and deployment operations."
  identity_store_id = local.identity_store_id
}

resource "aws_identitystore_group" "security_engineers" {
  display_name      = "SecurityEngineers"
  description       = "Security tooling and investigations."
  identity_store_id = local.identity_store_id
}

resource "aws_identitystore_group" "auditors" {
  display_name      = "Auditors"
  description       = "Audit and reporting, read-only."
  identity_store_id = local.identity_store_id
}

resource "aws_identitystore_group" "billing_viewers" {
  display_name      = "BillingViewers"
  description       = "FinOps and cost analysis."
  identity_store_id = local.identity_store_id
}

resource "aws_identitystore_group" "developers" {
  display_name      = "Developers"
  description       = "Application developers."
  identity_store_id = local.identity_store_id
}

# ---- Account Assignments ------------------------------------
# "management" is added to the account keys when management_account_id is set (BillingViewer needs
# the management account to see consolidated billing).
locals {
  assignment_accounts = merge(
    var.accounts,
    var.management_account_id == "" ? {} : { management = var.management_account_id }
  )
}

# LandingZoneAdmin: every member account
resource "aws_ssoadmin_account_assignment" "admin_assignments" {
  for_each = var.accounts

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.landing_zone_admin.arn
  principal_id       = aws_identitystore_group.cloud_admins.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"
}

# PlatformEngineer: the accounts in platform_engineer_account_keys
resource "aws_ssoadmin_account_assignment" "platform_engineer_assignments" {
  for_each = { for k, v in local.assignment_accounts : k => v if contains(var.platform_engineer_account_keys, k) }

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_engineer.arn
  principal_id       = aws_identitystore_group.platform_engineers.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"
}

# SecurityEngineer and ReadOnly: every member account
resource "aws_ssoadmin_account_assignment" "security_engineer_assignments" {
  for_each = var.accounts

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.security_engineer.arn
  principal_id       = aws_identitystore_group.security_engineers.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"
}

resource "aws_ssoadmin_account_assignment" "read_only_assignments" {
  for_each = var.accounts

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn
  principal_id       = aws_identitystore_group.auditors.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"
}

# BillingViewer: the accounts in billing_viewer_account_keys (default: the management account)
resource "aws_ssoadmin_account_assignment" "billing_viewer_assignments" {
  for_each = { for k, v in local.assignment_accounts : k => v if contains(var.billing_viewer_account_keys, k) }

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.billing_viewer.arn
  principal_id       = aws_identitystore_group.billing_viewers.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"
}

# ApplicationDeveloper: the accounts in developer_account_keys (default: development)
resource "aws_ssoadmin_account_assignment" "developer_assignments" {
  for_each = { for k, v in var.accounts : k => v if contains(var.developer_account_keys, k) }

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.application_developer.arn
  principal_id       = aws_identitystore_group.developers.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"
}
