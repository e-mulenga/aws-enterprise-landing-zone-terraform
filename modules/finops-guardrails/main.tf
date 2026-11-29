# ============================================================
# Module: finops-guardrails - per-OU spend caps with an automatic SCP action
# ============================================================
# Complements the monitoring module, which already owns the organisation-wide monthly budget and the per-service
# anomaly monitor. This module adds:
#   * a monthly budget per OU (for example Sandbox) that covers the OU's member accounts together
#   * a budget action that attaches a "spend lock" SCP to the OU when actual spend crosses the threshold
#   * a per-account Cost Anomaly Detection monitor so one runaway account stands out
# The spend lock blocks NEW spend (instances, NAT gateways, databases, clusters). Resources that exist keep running.
# Reverse the action from the Budgets console, or detach the SCP, once the spend is understood.
# Cost: the first two action-enabled budgets are free (check AWS Budgets pricing beyond that). Cost Anomaly Detection is free.
# Region check: AWS Budgets and Cost Explorer are account-level billing APIs with no af-south-1 endpoint
# (docs.aws.amazon.com/general/latest/gr/billing.html, checked 2026-11-28). The monitoring module already calls them
# from the default provider, so this module does the same and uses no Ireland alias.
# Run it after the OUs and accounts exist: the budget filter lists the accounts found in each OU when you apply,
# so apply again after vending new accounts. An OU with no accounts gets no budget (see skipped_guardrails).
# ============================================================

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

data "aws_organizations_organizational_unit_child_accounts" "ou" {
  for_each = var.guardrails

  parent_id = each.value.ou_id
}

locals {
  prefix = "${var.organization_name}-${var.environment}"

  ou_accounts = {
    for k, g in var.guardrails : k => [
      for a in data.aws_organizations_organizational_unit_child_accounts.ou[k].accounts : a.id
    ]
  }

  budgeted = { for k, g in var.guardrails : k => g if length(local.ou_accounts[k]) > 0 }
}

# ---- The spend lock SCP (only attached by the budget action) -----
resource "aws_organizations_policy" "spend_lock" {
  count = length(var.guardrails) > 0 ? 1 : 0

  name        = "${local.prefix}-finops-spend-lock"
  description = "Attached by a budget action when an OU exceeds its monthly budget: denies creating new billable resources."
  type        = "SERVICE_CONTROL_POLICY"

  content = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "DenyNewSpendOverBudget"
        Effect   = "Deny"
        Action   = var.denied_actions
        Resource = "*"
        Condition = {
          ArnNotLike = { "aws:PrincipalARN" = var.exempt_principal_arns }
        }
      },
    ]
  })
}

# ---- Role the Budgets service assumes to attach and detach the SCP ----
data "aws_iam_policy_document" "budgets_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["budgets.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "budget_actions" {
  count = length(var.guardrails) > 0 ? 1 : 0

  name               = "${local.prefix}-budget-actions"
  assume_role_policy = data.aws_iam_policy_document.budgets_assume.json

  tags = { Name = "${local.prefix}-budget-actions" }
}

data "aws_iam_policy_document" "budget_actions" {
  count = length(var.guardrails) > 0 ? 1 : 0

  statement {
    sid     = "AttachSpendLockOnly"
    actions = ["organizations:AttachPolicy", "organizations:DetachPolicy"]
    resources = concat(
      [aws_organizations_policy.spend_lock[0].arn],
      [for g in var.guardrails : g.ou_arn],
    )
  }
}

resource "aws_iam_role_policy" "budget_actions" {
  count = length(var.guardrails) > 0 ? 1 : 0

  name   = "attach-spend-lock"
  role   = aws_iam_role.budget_actions[0].id
  policy = data.aws_iam_policy_document.budget_actions[0].json
}

# ---- One budget and one action per OU --------------------------
resource "aws_budgets_budget" "guardrail" {
  for_each = local.budgeted

  name         = "${local.prefix}-${each.key}-guardrail"
  budget_type  = "COST"
  limit_amount = tostring(each.value.monthly_limit_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_filter {
    name   = "LinkedAccount"
    values = local.ou_accounts[each.key]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = each.value.action_threshold_percent
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }
}

resource "aws_budgets_budget_action" "spend_lock" {
  for_each = local.budgeted

  budget_name        = aws_budgets_budget.guardrail[each.key].name
  action_type        = "APPLY_SCP_POLICY"
  approval_model     = var.approval_model
  notification_type  = "ACTUAL"
  execution_role_arn = aws_iam_role.budget_actions[0].arn

  action_threshold {
    action_threshold_type  = "PERCENTAGE"
    action_threshold_value = each.value.action_threshold_percent
  }

  definition {
    scp_action_definition {
      policy_id  = aws_organizations_policy.spend_lock[0].id
      target_ids = [each.value.ou_id]
    }
  }

  subscriber {
    address           = var.alert_email
    subscription_type = "EMAIL"
  }

  depends_on = [aws_iam_role_policy.budget_actions]
}

# ---- Per-account anomaly monitor (free) -------------------------
resource "aws_ce_anomaly_monitor" "accounts" {
  count = var.enable_account_anomaly_monitor ? 1 : 0

  name              = "${local.prefix}-account-anomalies"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

resource "aws_ce_anomaly_subscription" "accounts" {
  count = var.enable_account_anomaly_monitor ? 1 : 0

  name             = "${local.prefix}-account-anomaly-alerts"
  frequency        = "DAILY"
  monitor_arn_list = [aws_ce_anomaly_monitor.accounts[0].arn]

  subscriber {
    type    = "EMAIL"
    address = var.alert_email
  }

  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      match_options = ["GREATER_THAN_OR_EQUAL"]
      values        = [tostring(var.anomaly_threshold_usd)]
    }
  }
}
