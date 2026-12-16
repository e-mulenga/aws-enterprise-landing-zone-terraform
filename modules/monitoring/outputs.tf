output "dashboard_name" {
  value = aws_cloudwatch_dashboard.main.dashboard_name
}

output "alerts_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "findings_log_group_name" {
  description = "Log group that receives GuardDuty, Security Hub and Config events."
  value       = one(aws_cloudwatch_log_group.findings[*].name)
}

output "alerts_topic_arn_us_east_1" {
  description = "Topic for the us-east-1 alarms (CIS and federation)."
  value       = aws_sns_topic.alerts_us_east_1.arn
}

output "alarm_catalogue" {
  description = "Every alarm this Landing Zone creates, keyed by short name: name, arn, kind (cis, federation, shared), region, topic_arn, scope, description. Other repositories read this and create no alarms."
  value       = local.alarm_catalogue
}

output "alarm_names" {
  description = "Names of all alarms in the catalogue."
  value       = sort([for a in values(local.alarm_catalogue) : a.name])
}

output "alarm_inventory" {
  description = "How many alarms exist, in total and per Region, so the account limit can be watched."
  value = {
    total                       = length(local.alarm_catalogue)
    by_region                   = { for r in local.alarm_regions : r => length([for a in values(local.alarm_catalogue) : a if a.region == r]) }
    standard_alarm_estimate_usd = length(local.alarm_catalogue) * 0.1
    note                        = "Estimate at the standard alarm price of USD 0.10 per month. Alarms on Metrics Insights queries are priced separately: check the CloudWatch pricing page."
  }
}

output "federation_role_prefix" {
  description = "Role name prefix the federation alarms treat as trusted (<prefix>-<environment>). The trust federation repository must use the same prefix."
  value       = local.federation_prefix
}
