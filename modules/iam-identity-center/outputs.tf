output "admin_group_id" {
  value = aws_identitystore_group.cloud_admins.group_id
}

output "administrator_perm_set_arn" {
  value = aws_ssoadmin_permission_set.landing_zone_admin.arn
}

output "read_only_perm_set_arn" {
  value = aws_ssoadmin_permission_set.read_only.arn
}

output "developer_perm_set_arn" {
  value = aws_ssoadmin_permission_set.application_developer.arn
}

output "permission_set_arns" {
  description = "ARNs of every permission set, by name."
  value       = local.permission_set_arns
}

output "permission_set_names" {

  value = sort(
    keys(
      local.permission_set_arns
    )
  )
}

output "sso_instance_arn" {
  description = "ARN of the AWS IAM Identity Center instance."
  value       = try(local.sso_instance_arn, null)
}

output "identity_store_id" {
  description = "Identity Store ID associated with AWS IAM Identity Center."
  value       = try(local.identity_store_id, null)
}

output "entra_group_assignments" {
  description = "Entra group assignments created here: group display name, permission set and account key by assignment."
  value = {
    for k, v in local.entra_assignment_targets : k => {
      group          = var.entra_group_assignments[v.group_name].group_display_name
      permission_set = v.permission_set
      account        = v.account_key
    }
  }
}

output "saml_fallback_role_arns" {
  description = "Fallback IAM roles by persona. Empty when the fallback is off."
  value       = { for k, r in aws_iam_role.fallback_persona : k => r.arn }
}

output "saml_fallback_entra_role_values" {
  description = "Values for the Entra app roles (ProviderARN,RoleARN) by persona. Empty when the fallback is off."
  value       = { for k, r in aws_iam_role.fallback_persona : k => "${aws_iam_saml_provider.entra[0].arn},${r.arn}" }
}
