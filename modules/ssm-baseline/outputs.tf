output "session_document_name" {
  description = "Session Manager preferences document."
  value       = aws_ssm_document.session_preferences.name
}

output "session_log_group_name" {
  description = "Log group that receives every Session Manager session."
  value       = aws_cloudwatch_log_group.sessions.name
}

output "instance_profile_name" {
  description = "Attach to EC2 instances so they register with Systems Manager."
  value       = aws_iam_instance_profile.managed_instance.name
}

output "instance_role_arn" {
  description = "Role behind the instance profile."
  value       = aws_iam_role.managed_instance.arn
}

output "parameter_names" {
  description = "Names of the Parameter Store parameters published by this module."
  value       = sort([for p in aws_ssm_parameter.config : p.name])
}
