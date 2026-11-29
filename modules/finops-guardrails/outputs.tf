output "spend_lock_policy_id" {
  description = "SCP the budget action attaches to an OU that exceeds its budget, or null when there are no guardrails."
  value       = one(aws_organizations_policy.spend_lock[*].id)
}

output "budget_names" {
  description = "Guardrail budget names by guardrail key."
  value       = { for k, b in aws_budgets_budget.guardrail : k => b.name }
}

output "skipped_guardrails" {
  description = "Guardrails with no active account in their OU yet, so no budget exists for them. Apply again after vending accounts."
  value       = [for k in keys(var.guardrails) : k if !contains(keys(local.budgeted), k)]
}

output "account_anomaly_monitor_arn" {
  description = "Per-account Cost Anomaly Detection monitor, or null when it is off."
  value       = one(aws_ce_anomaly_monitor.accounts[*].arn)
}
