# ============================================================
# Legacy fallback: IAM SAML federation with Microsoft Entra ID (opt-in, off by default).
# For accounts or Regions where Identity Center is not used. Roles are capped by a permission
# boundary that blocks IAM escalation, audit tampering and calls outside the approved Regions.
# There is no administrator role here: administrator access is an Identity Center permission set
# assigned to a PIM-managed group (entra_group_assignments).
# IAM is global, so these resources do not depend on the Identity Center Region.
# ============================================================

data "aws_caller_identity" "fallback" {
  count = var.enable_iam_saml_fallback ? 1 : 0
}

data "aws_partition" "fallback" {
  count = var.enable_iam_saml_fallback ? 1 : 0
}

locals {
  fallback_prefix     = "${var.organization_name}-${var.environment}-entra"
  boundary_name       = "${local.fallback_prefix}-federation-boundary"
  fallback_partition  = one(data.aws_partition.fallback[*].partition)
  fallback_account_id = one(data.aws_caller_identity.fallback[*].account_id)
  boundary_arn        = var.enable_iam_saml_fallback ? "arn:${local.fallback_partition}:iam::${local.fallback_account_id}:policy/${local.boundary_name}" : null

  fallback_global_services = ["iam:*", "organizations:*", "sts:*", "cloudfront:*", "route53:*", "route53domains:*", "support:*", "budgets:*", "ce:*", "account:*", "health:*", "trustedadvisor:*", "waf:*", "globalaccelerator:*"]

  fallback_personas = var.enable_iam_saml_fallback ? {
    readonly = {
      policy_arn = "arn:${local.fallback_partition}:iam::aws:policy/ReadOnlyAccess"
      purpose    = "Auditors and viewers"
    }
    devops = {
      policy_arn = "arn:${local.fallback_partition}:iam::aws:policy/PowerUserAccess"
      purpose    = "Engineers and builders"
    }
    securityauditor = {
      policy_arn = "arn:${local.fallback_partition}:iam::aws:policy/SecurityAudit"
      purpose    = "Security reviewers"
    }
  } : {}
}

resource "aws_iam_saml_provider" "entra" {
  count = var.enable_iam_saml_fallback ? 1 : 0

  name                   = local.fallback_prefix
  saml_metadata_document = var.saml_metadata_document

  lifecycle {
    precondition {
      condition     = length(var.saml_metadata_document) > 0
      error_message = "enable_iam_saml_fallback needs the Entra Federation Metadata XML (entra_saml_metadata_path)."
    }
  }
}

data "aws_iam_policy_document" "fallback_boundary" {
  count = var.enable_iam_saml_fallback ? 1 : 0

  statement {
    sid       = "AllowWithinBoundary"
    effect    = "Allow"
    actions   = ["*"]
    resources = ["*"]
  }

  statement {
    sid    = "DenyIdentityEscalation"
    effect = "Deny"
    actions = [
      "iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile", "iam:UpdateLoginProfile",
      "iam:AttachUserPolicy", "iam:PutUserPolicy", "iam:UpdateAssumeRolePolicy",
      "iam:CreateSAMLProvider", "iam:UpdateSAMLProvider", "iam:DeleteSAMLProvider",
      "iam:CreateOpenIDConnectProvider", "organizations:*",
    ]
    resources = ["*"]
  }

  # New roles must carry this boundary, so a federated user cannot mint an unbounded role.
  statement {
    sid       = "RequireBoundaryOnNewRoles"
    effect    = "Deny"
    actions   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "iam:PermissionsBoundary"
      values   = [local.boundary_arn]
    }
  }

  statement {
    sid       = "ProtectBoundary"
    effect    = "Deny"
    actions   = ["iam:DeleteRolePermissionsBoundary", "iam:DeletePolicy", "iam:CreatePolicyVersion", "iam:SetDefaultPolicyVersion"]
    resources = [local.boundary_arn]
  }

  statement {
    sid    = "DenyAuditTampering"
    effect = "Deny"
    actions = [
      "cloudtrail:DeleteTrail", "cloudtrail:StopLogging", "cloudtrail:UpdateTrail", "cloudtrail:PutEventSelectors",
      "guardduty:DeleteDetector", "guardduty:DisassociateFromMasterAccount", "guardduty:UpdateDetector",
      "securityhub:DisableSecurityHub", "config:StopConfigurationRecorder", "config:DeleteConfigurationRecorder",
    ]
    resources = ["*"]
  }

  statement {
    sid         = "DenyOutsideApprovedRegions"
    effect      = "Deny"
    not_actions = local.fallback_global_services
    resources   = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = var.approved_regions
    }
  }
}

resource "aws_iam_policy" "fallback_boundary" {
  # checkov:skip=CKV_AWS_288:Boundary policy; it caps other roles and its Allow * is narrowed by the explicit denies
  # checkov:skip=CKV_AWS_289:Boundary policy; permissions are granted by the managed policies on each role
  # checkov:skip=CKV_AWS_290:Boundary policy; write access is limited by the explicit denies and the role policies
  # checkov:skip=CKV_AWS_355:Boundary policy; resource scope is "*" by design and capped by the role policies
  # checkov:skip=CKV_AWS_286:Boundary policy; privilege escalation is denied explicitly
  # checkov:skip=CKV_AWS_287:Boundary policy; credential exposure actions are not granted by the role policies
  count = var.enable_iam_saml_fallback ? 1 : 0

  name        = local.boundary_name
  description = "Permission boundary for Entra federated roles"
  policy      = data.aws_iam_policy_document.fallback_boundary[0].json
}

data "aws_iam_policy_document" "fallback_trust" {
  count = var.enable_iam_saml_fallback ? 1 : 0

  statement {
    sid     = "AllowEntraSamlFederation"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithSAML"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_saml_provider.entra[0].arn]
    }

    condition {
      test     = "StringEquals"
      variable = "SAML:aud"
      values   = ["https://signin.aws.amazon.com/saml"]
    }
  }
}

resource "aws_iam_role" "fallback_persona" {
  for_each = local.fallback_personas

  name                 = "${local.fallback_prefix}-${each.key}"
  description          = "Entra federated role: ${each.value.purpose}"
  assume_role_policy   = data.aws_iam_policy_document.fallback_trust[0].json
  max_session_duration = var.saml_fallback_session_seconds
  permissions_boundary = aws_iam_policy.fallback_boundary[0].arn

  tags = { Persona = each.key }
}

resource "aws_iam_role_policy_attachment" "fallback_persona" {
  for_each = local.fallback_personas

  role       = aws_iam_role.fallback_persona[each.key].name
  policy_arn = each.value.policy_arn
}
