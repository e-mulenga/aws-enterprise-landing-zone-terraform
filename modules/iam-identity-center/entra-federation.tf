# ============================================================
# Microsoft Entra ID federation (merged from aws-entra-identity-federation)
#
# Entra groups reach the Identity Center identity store through SCIM. This file only looks those
# groups up and assigns them to the permission sets defined in main.tf. Users and groups are never
# created here. The groups must exist (SCIM sync run) before the assignment is applied.
# ============================================================

locals {
  permission_set_arns = merge(
    {
      LandingZoneAdmin     = aws_ssoadmin_permission_set.landing_zone_admin.arn
      PlatformEngineer     = aws_ssoadmin_permission_set.platform_engineer.arn
      SecurityEngineer     = aws_ssoadmin_permission_set.security_engineer.arn
      ReadOnly             = aws_ssoadmin_permission_set.read_only.arn
      BillingViewer        = aws_ssoadmin_permission_set.billing_viewer.arn
      ApplicationDeveloper = aws_ssoadmin_permission_set.application_developer.arn
    },
    { for k, p in aws_ssoadmin_permission_set.custom : k => p.arn }
  )

  entra_assignment_targets = merge([
    for name, a in var.entra_group_assignments : {
      for acct in a.account_keys :
      "${name}/${acct}" => {
        group_name     = name
        permission_set = a.permission_set
        account_key    = acct
      }
    }
  ]...)
}

data "aws_identitystore_group" "entra" {
  for_each = var.entra_group_assignments

  identity_store_id = local.identity_store_id

  alternate_identifier {
    unique_attribute {
      attribute_path  = "DisplayName"
      attribute_value = each.value.group_display_name
    }
  }
}

resource "aws_ssoadmin_account_assignment" "entra_group" {
  for_each = local.entra_assignment_targets

  instance_arn       = local.sso_instance_arn
  permission_set_arn = local.permission_set_arns[each.value.permission_set]

  principal_id   = data.aws_identitystore_group.entra[each.value.group_name].group_id
  principal_type = "GROUP"

  target_id   = local.assignment_accounts[each.value.account_key]
  target_type = "AWS_ACCOUNT"

  lifecycle {
    precondition {
      condition     = contains(keys(local.permission_set_arns), each.value.permission_set)
      error_message = "permission_set '${each.value.permission_set}' does not exist. Use LandingZoneAdmin, PlatformEngineer, SecurityEngineer, ReadOnly, BillingViewer, ApplicationDeveloper or a custom permission set name."
    }
    precondition {
      condition     = contains(keys(local.assignment_accounts), each.value.account_key)
      error_message = "account key '${each.value.account_key}' is not available (${join(", ", keys(local.assignment_accounts))}). The key \"management\" needs management_account_id."
    }
  }
}
