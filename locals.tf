locals {
  default_tags = merge(
    {
      Project     = "aws-enterprise-landing-zone"
      ManagedBy   = "Terraform"
      Owner       = var.owner
      CostCenter  = var.cost_center
      Environment = var.environment
      Repository  = "aws-enterprise-landing-zone"
      Portfolio   = "enterprise-cloud-platform"
    },
    var.required_tags
  )

  # Increment when an output name or shape changes in a breaking way.
  contract_schema_version = "3"
}

# ============================================================
# Shared values: computed once here and exposed as root outputs
# ============================================================
locals {
  guardduty_detector_id = try(module.guardduty[0].detector_id, var.existing_guardduty_detector_id == "" ? null : var.existing_guardduty_detector_id)
  config_recorder_name  = try(module.config[0].recorder_name, var.existing_config_recorder_name == "" ? null : var.existing_config_recorder_name)

  region_outputs = {
    af_south_1 = {
      region              = module.networking_af_south_1.region
      vpc_id              = module.networking_af_south_1.vpc_id
      vpc_cidr            = module.networking_af_south_1.vpc_cidr
      vpc_cidr_block      = module.networking_af_south_1.vpc_cidr_block
      azs                 = module.networking_af_south_1.azs
      public_subnet_ids   = module.networking_af_south_1.public_subnet_ids
      private_subnet_ids  = module.networking_af_south_1.private_subnet_ids
      database_subnet_ids = module.networking_af_south_1.database_subnet_ids
      db_subnet_group     = module.networking_af_south_1.database_subnet_group_name
      nat_public_ips      = module.networking_af_south_1.nat_public_ips
    }
    eu_west_1 = {
      region              = module.networking_eu_west_1.region
      vpc_id              = module.networking_eu_west_1.vpc_id
      vpc_cidr            = module.networking_eu_west_1.vpc_cidr
      vpc_cidr_block      = module.networking_eu_west_1.vpc_cidr_block
      azs                 = module.networking_eu_west_1.azs
      public_subnet_ids   = module.networking_eu_west_1.public_subnet_ids
      private_subnet_ids  = module.networking_eu_west_1.private_subnet_ids
      database_subnet_ids = module.networking_eu_west_1.database_subnet_ids
      db_subnet_group     = module.networking_eu_west_1.database_subnet_group_name
      nat_public_ips      = module.networking_eu_west_1.nat_public_ips
    }
  }
}

locals {
  interface_endpoints_in_primary = (
    var.enable_interface_endpoints_primary
    ? var.interface_endpoints
    : []
  )

  # Explicit Landing Zone design:
  # no automatic service discovery and no DR fallback calculation.
  interface_endpoints_dr_fallback = []

  deploy_vpc_endpoints_dr = var.enable_interface_endpoints_dr

  # Interface VPC Endpoint configuration by region, shared between the
  # vpc_interface_endpoints output and the available_endpoint_services output.
  vpc_interface_endpoints = {
    af_south_1 = {
      enabled             = length(module.vpc_endpoints_af_south_1) > 0
      security_group_id   = try(module.vpc_endpoints_af_south_1[0].security_group_id, null)
      endpoint_ids        = try(module.vpc_endpoints_af_south_1[0].endpoint_ids, {})
      endpoint_dns_names  = try(module.vpc_endpoints_af_south_1[0].endpoint_dns_names, {})
      service_names       = try(module.vpc_endpoints_af_south_1[0].service_names, [])
      private_dns_enabled = try(module.vpc_endpoints_af_south_1[0].private_dns_enabled, null)
    }
    eu_west_1 = {
      enabled             = var.enable_interface_endpoints_dr
      deployed            = local.deploy_vpc_endpoints_dr
      security_group_id   = try(module.vpc_endpoints_eu_west_1[0].security_group_id, null)
      endpoint_ids        = try(module.vpc_endpoints_eu_west_1[0].endpoint_ids, {})
      endpoint_dns_names  = try(module.vpc_endpoints_eu_west_1[0].endpoint_dns_names, {})
      service_names       = try(module.vpc_endpoints_eu_west_1[0].service_names, [])
      private_dns_enabled = try(module.vpc_endpoints_eu_west_1[0].private_dns_enabled, null)
    }
  }
}

# ============================================================
# Per-OU service control policies (built-in guards plus var.ou_scps)
# ============================================================
locals {
  builtin_ou_scps = var.enable_ou_scps ? {
    "sandbox-cost-guard" = {
      description = "Sandbox accounts: small instance families only and no NAT gateways."
      target_ous  = ["sandbox"]
      statements_json = jsonencode([
        {
          Sid       = "DenyLargeInstances"
          Effect    = "Deny"
          Action    = "ec2:RunInstances"
          Resource  = "arn:aws:ec2:*:*:instance/*"
          Condition = { StringNotLike = { "ec2:InstanceType" = ["t3.*", "t3a.*", "t4g.*"] } }
        },
        {
          Sid      = "DenyNatGateways"
          Effect   = "Deny"
          Action   = "ec2:CreateNatGateway"
          Resource = "*"
        },
      ])
    }
    "workload-telemetry-guard" = {
      description = "Workload accounts cannot switch off network telemetry or leave the organisation."
      target_ous  = ["workloads"]
      statements_json = jsonencode([
        {
          Sid    = "DenyDisableNetworkTelemetry"
          Effect = "Deny"
          Action = [
            "ec2:DeleteFlowLogs",
            "route53resolver:DeleteResolverQueryLogConfig",
            "route53resolver:DisassociateResolverQueryLogConfig",
          ]
          Resource = "*"
        },
        {
          Sid      = "DenyLeaveOrganization"
          Effect   = "Deny"
          Action   = "organizations:LeaveOrganization"
          Resource = "*"
        },
      ])
    }
  } : {}

  ou_scps = merge(local.builtin_ou_scps, var.ou_scps)
}

# ============================================================
# IAM Identity Center (SSO) instance and identity store
# ============================================================
locals {
  sso_instance_arn  = var.enable_identity_center ? try(module.iam_identity_center[0].sso_instance_arn, null) : null
  identity_store_id = var.enable_identity_center ? try(module.iam_identity_center[0].identity_store_id, null) : null
  has_sso_instance  = local.sso_instance_arn != null && local.sso_instance_arn != ""
}

# ============================================================
# Sharing, Systems Manager and FinOps helpers
# ============================================================
locals {
  # OU ARNs, the principal format RAM and Budgets expect.
  ou_arns = {
    for k, id in module.organization.ou_ids : k => "arn:${data.aws_partition.current.partition}:organizations::${module.organization.master_account_id}:ou/${module.organization.organization_id}/${id}"
  }

  ram_subnet_arns = [
    for id in module.networking_af_south_1.private_subnet_ids :
    "arn:${data.aws_partition.current.partition}:ec2:${module.networking_af_south_1.region}:${data.aws_caller_identity.current.account_id}:subnet/${id}"
  ]

  # Built-in shares appear only when at least one OU is named; extra shares come straight from var.ram_extra_shares.
  ram_builtin_shares = {
    "private-subnets" = {
      resource_arns = local.ram_subnet_arns
      principals    = [for k in var.ram_share_private_subnets_with_ous : local.ou_arns[k]]
    }
    "dns-firewall" = {
      resource_arns = [try(module.dns_security_af_south_1[0].firewall_rule_group_arn, "")]
      principals    = [for k in var.ram_share_dns_firewall_with_ous : local.ou_arns[k]]
    }
  }

  ram_shares = merge(
    {
      for k, s in local.ram_builtin_shares : k => s
      if length(s.principals) > 0 && (k != "dns-firewall" || length(module.dns_security_af_south_1) > 0)
    },
    {
      for name, s in var.ram_extra_shares : name => {
        resource_arns = s.resource_arns
        principals    = [for k in s.ou_keys : local.ou_arns[k]]
      }
    },
  )

  # Non-secret Landing Zone values published to Parameter Store under /<organisation>/<environment>/.
  ssm_parameters = merge(
    {
      "regions/primary"                    = { value = module.networking_af_south_1.region }
      "regions/dr"                         = { value = module.networking_eu_west_1.region }
      "regions/global"                     = { value = data.aws_region.global.name }
      "regions/allowed"                    = { value = join(",", var.allowed_regions), type = "StringList" }
      "network/primary/vpc-id"             = { value = module.networking_af_south_1.vpc_id }
      "network/primary/vpc-cidr"           = { value = module.networking_af_south_1.vpc_cidr_block }
      "network/primary/private-subnet-ids" = { value = join(",", module.networking_af_south_1.private_subnet_ids), type = "StringList" }
      "logging/cloudtrail-bucket"          = { value = module.logging.cloudtrail_bucket_name }
      "logging/config-bucket"              = { value = module.logging.config_bucket_name }
    },
    { for k, v in var.ssm_extra_parameters : k => { value = v } },
  )
}
