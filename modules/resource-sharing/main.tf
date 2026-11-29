# ============================================================
# Module: resource-sharing - AWS Resource Access Manager (RAM)
# ============================================================
# Central networking and DNS stay in the networking account and are shared to Organizational Units instead of
# being copied into each workload account. Typical shares: private subnets, Route 53 DNS Firewall rule groups,
# Route 53 Resolver rules, Transit Gateways.
# RAM is regional: this module runs with the provider of the Region that owns the resources (af-south-1).
# Cost: RAM is free; you only pay for the shared resources.
# Turning on sharing with the organisation is an organisation-wide setting. Destroying that resource turns it off
# again and ends every share that relies on it, so remove shares first.
# Region check: AWS Resource Access Manager is listed for af-south-1 and eu-west-1
# (docs.aws.amazon.com/general/latest/gr/ram.html, checked 2026-11-28), so no Ireland alias is used.
# ============================================================

locals {
  prefix = "${var.organization_name}-${var.environment}"

  # Index keys keep for_each keys known at plan time even when the ARNs are only known after apply.
  resource_associations = merge([
    for sk, s in var.shares : {
      for i, arn in s.resource_arns : "${sk}/${i}" => { share = sk, arn = arn }
    }
  ]...)

  principal_associations = merge([
    for sk, s in var.shares : {
      for i, p in s.principals : "${sk}/${i}" => { share = sk, principal = p }
    }
  ]...)
}

resource "aws_ram_sharing_with_organization" "this" {
  count = var.enable_sharing_with_organization ? 1 : 0
}

resource "aws_ram_resource_share" "this" {
  for_each = var.shares

  name                      = "${local.prefix}-${each.key}"
  allow_external_principals = false

  tags = { Name = "${local.prefix}-${each.key}" }

  depends_on = [aws_ram_sharing_with_organization.this]
}

resource "aws_ram_resource_association" "this" {
  for_each = local.resource_associations

  resource_arn       = each.value.arn
  resource_share_arn = aws_ram_resource_share.this[each.value.share].arn
}

resource "aws_ram_principal_association" "this" {
  for_each = local.principal_associations

  principal          = each.value.principal
  resource_share_arn = aws_ram_resource_share.this[each.value.share].arn
}
