# ============================================================
# AWS Enterprise Landing Zone - Root Outputs (the consumer contract)
# ============================================================
# Other repositories consume these through terraform_remote_state
# (see docs/consumption-guide.md). Keep names stable; bump
# contract_schema_version in locals.tf for any breaking change.
#
# A value is null when its service is not deployed in this environment.
# ============================================================

output "Outputs" {
  value = {

    organisation = {
      organization_id            = module.organization.organization_id, description = "Account ID of the Security account."
      organization_arn           = module.organization.organization_arn, description = "AWS Organisation ARN."
      ou_ids                     = module.organization.ou_ids, description = "Organisational Unit IDs by name."
      security_account_id        = module.accounts.security_account_id, description = "Account ID of the Security account."
      logging_account_id         = module.accounts.logging_account_id, description = "Account ID of the Logging account."
      shared_services_account_id = module.accounts.shared_services_account_id, description = "Account ID of the Shared Services account."
      development_account_id     = module.accounts.development_account_id, description = "Account ID of the Development account."
      production_account_id      = module.accounts.production_account_id, description = "Account ID of the Production account."
      additional_account_ids     = module.accounts.additional_account_ids, description = "Additional Account IDs."
    }

    route53 = {
      zone_id     = module.dns.route53_zone_id, description = "Existing hosted zone ID. null if route53_domain_name is not set."
      domain_name = module.dns.route53_domain_name, description = "Existing domain name."
    }

    regions = {
      primary = module.networking_af_south_1.region, description = "Primary workload Region."
      dr      = module.networking_eu_west_1.region, description = "Secondary / disaster recovery Region."
      global  = data.aws_region.global.name, description = "Global services Region (CloudFront certificates, Cost and Usage Report, global-event alarms)."
      allowed = var.allowed_regions, description = "Approved Regions enforced by the RegionRestriction SCP."
    }

    certificates = {
      regional   = module.dns.certificate_arn, description = "Regional certificate in the primary Region."
      cloudfront = module.dns.cloudfront_certificate_arn, description = "Certificate in us-east-1 for CloudFront."
    }

    ecr = {
      repositories = try(module.ecr[0].ecr_repository_urls, {}), description = "Shared ECR repository URLs by short name."
    }

    github_oidc = {
      provider_arn = try(module.github_oidc[0].github_oidc_provider_arn, null), description = "GitHub OIDC provider ARN. null when github_oidc_mode = disabled."
      role_arns    = try(module.github_oidc[0].role_arns, {}), description = "Optional GitHub Actions role ARNs."
    }

    networking = {
      primary_region = module.networking_af_south_1.region, description = "Primary workload Region."
      dr_region      = module.networking_eu_west_1.region, description = "Secondary / disaster recovery Region."
      global_region  = data.aws_region.global.name, description = "Global services Region (CloudFront certificates, Cost and Usage Report, global-event alarms)."
      af-south-1 = {
        region                   = module.networking_af_south_1.region, description = "Primary Region (af-south-1) networking."
        vpc_id                   = module.networking_af_south_1.vpc_id
        vpc_cidr_block           = module.networking_af_south_1.vpc_cidr_block
        azs                      = module.networking_af_south_1.azs
        public_subnet_ids        = module.networking_af_south_1.public_subnet_ids
        private_subnet_ids       = module.networking_af_south_1.private_subnet_ids
        database_subnet_ids      = module.networking_af_south_1.database_subnet_ids
        db_subnet_group          = module.networking_af_south_1.database_subnet_group_name
        nat_public_ips           = module.networking_af_south_1.nat_public_ips
        private_route_table_ids  = module.networking_af_south_1.private_route_table_ids
        public_route_table_ids   = module.networking_af_south_1.public_route_table_ids
        database_route_table_ids = module.networking_af_south_1.database_route_table_ids
      }
      eu-west-1 = {
        region                   = module.networking_eu_west_1.region, description = "Disaster recovery Region (eu-west-1) networking."
        vpc_id                   = module.networking_eu_west_1.vpc_id
        vpc_cidr_block           = module.networking_eu_west_1.vpc_cidr_block
        azs                      = module.networking_eu_west_1.azs
        public_subnet_ids        = module.networking_eu_west_1.public_subnet_ids
        private_subnet_ids       = module.networking_eu_west_1.private_subnet_ids
        database_subnet_ids      = module.networking_eu_west_1.database_subnet_ids
        db_subnet_group          = module.networking_eu_west_1.database_subnet_group_name
        nat_public_ips           = module.networking_eu_west_1.nat_public_ips
        private_route_table_ids  = module.networking_eu_west_1.private_route_table_ids
        public_route_table_ids   = module.networking_eu_west_1.public_route_table_ids
        database_route_table_ids = module.networking_eu_west_1.database_route_table_ids
      }
      availability_zones    = module.networking_af_south_1.azs, description = "Availability Zones used in the primary region."
      availability_zones_dr = module.networking_eu_west_1.azs, description = "Availability Zones used in the DR region."
      flow_log_group_names = {
        af_south_1   = try(module.vpc_flow_logs_af_south_1[0].log_group_name, null)
        eu_west_1    = try(module.vpc_flow_logs_eu_west_1[0].log_group_name, null)
      }, description = "CloudWatch log group names for VPC Flow Logs."
      vpc_flow_logs = {
        af_south_1 = {
          flow_log_ids  = try(module.vpc_flow_logs_af_south_1[0].flow_log_ids, [])
          log_group     = try(module.vpc_flow_logs_af_south_1[0].log_group_name, null)
          destination   = try(module.vpc_flow_logs_af_south_1[0].destination, null)
          bucket_prefix = try(module.vpc_flow_logs_af_south_1[0].s3_key_prefix, null)
        }
        eu_west_1 = {
          flow_log_ids  = try(module.vpc_flow_logs_eu_west_1[0].flow_log_ids, [])
          log_group     = try(module.vpc_flow_logs_eu_west_1[0].log_group_name, null)
          destination   = try(module.vpc_flow_logs_eu_west_1[0].destination, null)
          bucket_prefix = try(module.vpc_flow_logs_eu_west_1[0].s3_key_prefix, null)
        }
      }, description                           = "VPC Flow Log configuration by Region."
      dns_query_log_group_name                 = try(module.dns_security_af_south_1[0].query_log_group_name, null), description = "Log group with Route 53 Resolver query logs for the af-south-1 VPC, or null when off."
      dns_firewall_rule_group_id               = try(module.dns_security_af_south_1[0].firewall_rule_group_id, null), description = "Route 53 DNS Firewall rule group for the af-south-1 VPC, or null when no domains are blocked."
      interface_endpoint_security_group_id     = try(module.vpc_endpoints_af_south_1[0].security_group_id, null), description = "Shared security group attached to every Interface endpoint in the primary VPC (af-south-1). null when interface endpoints are not deployed."
      interface_endpoints                      = try(module.vpc_endpoints_af_south_1[0].endpoint_ids, {}), description = "Interface endpoint IDs in the primary VPC (af-south-1), keyed sqs, sns, secretsmanager, logs, eventbridge, kms, monitoring, xray, ecr_api, ecr_dkr, sts. Only deployed services appear; {} when not deployed."
      interface_endpoints_dr                   = try(module.vpc_endpoints_eu_west_1[0].endpoint_ids, {}), description = "Interface endpoint IDs in the DR VPC (eu-west-1), keyed sqs, sns, secretsmanager, logs, eventbridge, kms, monitoring, xray, ecr_api, ecr_dkr, sts. Only deployed services appear; {} when not deployed."
      interface_endpoints_dr_fallback_services = local.interface_endpoints_dr_fallback, description = "Services that af-south-1 does not offer as Interface endpoints and that are served from the eu-west-1 DR VPC instead (see interface_endpoints_fallback_to_dr). Their IDs are under vpc_interface_endpoints.eu_west_1. [] when none."
      gateway_endpoint_ids                     = module.networking_af_south_1.gateway_endpoint_ids, description = "Gateway endpoint IDs by service."
      gateway_endpoint_services                = module.networking_af_south_1.gateway_endpoint_services, description = "Gateway endpoint service names managed by the Landing Zone."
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
      }, description = "Landing Zone Interface VPC Endpoint (PrivateLink) configuration by Region."
    }

    landing_zone = {
      contract_schema_version = local.contract_schema_version, description = "Version of the Landing Zone outputs contract."
      terraform_state = {
        bucket = var.state_bucket_name, description = "S3 bucket for the Landing Zone Terraform state."
        key    = var.state_key, description = "S3 key for the Landing Zone Terraform state."
        region = var.state_region, description = "Region of the S3 bucket for the Landing Zone Terraform state."
      }
    }

    backup = {
      vault_name   = try(module.backup[0].vault_name, null), description = "Primary backup vault. null when enable_backup = false."
      vault_arn    = try(module.backup[0].vault_arn, null)
      dr_vault_arn = try(module.backup[0].dr_vault_arn, null), description = "DR vault in eu-west-1. null unless cross-region copy is on."
    }

    kms = {
      key_strategy = module.kms.key_strategy, description = "aws-managed (dev/test) or customer-managed (prod)."

      key_arn = {
        cloudtrail = module.kms.cloudtrail_key_arn, description = "ARN of the KMS key encrypting CloudTrail logs."
        config     = module.kms.config_key_arn, description = "ARN of the KMS key encrypting Config logs."
        guardduty  = module.kms.guardduty_key_arn, description = "ARN of the KMS key encrypting GuardDuty findings."
        backup     = module.kms.backup_key_arn, description = "ARN of the KMS key encrypting Backup backups."
        shared_ai  = module.kms.shared_ai_key_arn, description = "shared-ai-key ARN. null with AWS managed keys."
        dr_replica = module.kms.dr_replica_key_arns, description = "eu-west-1 replicas of the shared keys by purpose. Empty unless dr_kms_replicas_enabled = true with customer managed keys."
        backup_dr  = module.kms.backup_dr_key_arn, description = "eu-west-1 replica of shared-backup-key, or null."
        sensitive  = true
      }

      key = {
        shared_keys = module.kms.shared_kms_keys, description = "Catalogue of shared-rds, shared-s3, shared-backup, shared-analytics and shared-ai keys (alias_name works in both strategies)."
      }

      id = {
        cloudtrail = module.kms.cloudtrail_key_id, description = "null when using AWS managed keys."
      }

    }

    identity_center = {

      enabled = var.enable_identity_center

      permission_set = {
        description = "IAM Identity Center permission set inventory."
        names       = sort(keys(try(module.iam_identity_center[0].permission_set_arns, {}))), description = "Names of every permission set, sorted alphabetically."
        arns        = try(module.iam_identity_center[0].permission_set_arns, {})
      }

      personas = {
        landing_zone_admin = {
          permission_set = "LandingZoneAdmin"
          purpose        = "Platform governance and administration"
        }

        platform_engineer = {
          permission_set = "PlatformEngineer"
          purpose        = "Infrastructure and deployment operations"
        }

        security_engineer = {
          permission_set = "SecurityEngineer"
          purpose        = "Security investigations and triage"
        }

        application_developer = {
          permission_set = "ApplicationDeveloper"
          purpose        = "Application deployment and support"
        }

        billing_viewer = {
          permission_set = "BillingViewer"
          purpose        = "Cost management and FinOps"
        }

        read_only = {
          permission_set = "ReadOnly"
          purpose        = "Audit and reporting"
        }
      }

      sso = {
        sso_instance_arn = try(local.sso_instance_arn, null), description = "ARN of the AWS IAM Identity Center instance."
      }

      store = {
        id = var.enable_identity_center ? try(module.iam_identity_center[0].identity_store_id, null) : null, description = "Identity Store ID associated with AWS IAM Identity Center."
      }

      instance_arn = {
        arn = (var.enable_identity_center ? try(module.iam_identity_center[0].sso_instance_arn, null) : null)
      }

      integration_status = {
      entra_groups_configured = length(try(module.iam_identity_center[0].entra_group_assigments, {})) > 0 }


      # entra_group_assignments = {
      #   for k, v in local.entra_assignment_targets : k => {
      #     group          = var.entra_group_assignments[v.group_name].group_display_name
      #     permission_set = v.permission_set
      #     account        = v.account_key
      #   }
      # }, description = "Entra group assignments created here: group display name, permission set and account key by assignment."

      saml = {
        iam_fallback_role_arns         = try(module.iam_identity_center[0].saml_fallback_role_arns, {}), description = "Fallback IAM roles by persona. Empty when the fallback is off."
        iam_fallback_entra_role_values = try(module.iam_identity_center[0].saml_fallback_entra_role_values, {}), description = "Values for the Entra app roles (ProviderARN,RoleARN) by persona. Empty when the fallback is off."
      }
    }

    monitoring = {
      landing_zone_dashboard_name = try(module.monitoring[0].dashboard_name, null)
      observability_sink_arn      = try(module.observability[0].sink_arn, null)
      dashboard_name              = try(module.monitoring[0].dashboard_name, null)
      alarm_names                 = try(one(module.monitoring[*].alarm_names), [])
      topic_arn                   = try(module.monitoring[0].alerts_topic_arn, null)
      security_topic_arn          = try(module.monitoring[0].alerts_topic_arn_us_east_1, null)
      alarm_catalogue             = try(module.monitoring[0].alarm_catalogue, {})
      federation_role_prefix      = try(module.monitoring[0].federation_role_prefix, null)
      alarm_inventory             = try(module.monitoring[0].alarm_inventory, { total = 0, by_region = {} })
    }

    ai_governance = {
      bedrock = {
        guardrails_enabled         = try(module.ai_governance[0].bedrock_guardrails_enabled, false)
        guardrail_id               = try(module.ai_governance[0].guardrail_id, null)
        guardrail_version          = try(module.ai_governance[0].guardrail_version, null)
        approved_models_policy_arn = try(module.ai_governance[0].approved_models_policy_arn, null)
      }
      ai_audit_bucket_name = try(module.ai_governance[0].ai_audit_bucket_name, null)
      ai_region            = var.aws_dr_region
    }

    service_catalog = {
      description      = "Launch role name. Shared accounts need a role with this name before they can launch products."
      launch_role_name = try(module.service_catalog[0].launch_role_name, null)
      portfolio_id     = try(module.service_catalog[0].portfolio_id, null)
      product_ids      = try(module.service_catalog[0].product_ids, {})
    }

    ssm = {
      session_document_name = try(module.ssm_baseline[0].session_document_name, null), description = "Session Manager preferences document, or null when the SSM baseline is off."
      log_group_name        = try(module.ssm_baseline[0].session_log_group_name, null), description = "Log group that receives Session Manager sessions, or null when off."
      instance_profile_name = try(module.ssm_baseline[0].instance_profile_name, null), description = "Instance profile that makes EC2 instances Systems Manager managed nodes, or null when off."
      parameter_names       = try(module.ssm_baseline[0].parameter_names, []), description = "Parameter Store names published for workloads, or an empty list when off."
    }

    ram = {
      share_arns = try(module.resource_sharing[0].share_arns, {}), description = "RAM resource share ARNs by share name. Empty when off or nothing is shared."
    }

    finops = {
      spend_lock_policy_id   = try(module.finops_guardrails[0].spend_lock_policy_id, null), description = "SCP that budget actions attach to an OU over budget, or null when finops guardrails are off."
      guardrail_budget_names = try(module.finops_guardrails[0].budget_names, {}), description = "Guardrail budget names by guardrail key. Empty when off."
      skipped_guardrails     = try(module.finops_guardrails[0].skipped_guardrails, []), description = "Guardrails whose OU has no account yet, so no budget exists. Apply again after vending accounts."
    }

    scp = {
      ou_policy_ids                 = try(module.scp[0].ou_policy_ids, {}), description = "IDs of the per-OU service control policies, by policy name."
      baseline_guardrails_policy_id = try(module.scp[0].baseline_guardrails_policy_id, null), description = "ID of the consolidated BaselineGuardrails SCP."
      region_restriction_policy_id  = try(module.scp[0].region_restriction_policy_id, null), description = "ID of the RegionRestriction SCP."
    }

    detection = {
      guardduty_detector_id = local.guardduty_detector_id, description = "GuardDuty detector ID (managed or existing). null if none."
    }

    security_hub = {
      enabled    = var.securityhub_enabled, description = "true when this stack enables Security Hub."
      account_id = var.securityhub_enabled ? data.aws_caller_identity.current.account_id : null, description = "Account that runs Security Hub. null when disabled."
    }

    logging_buckets = {
      log_buckets = module.logging.buckets, description = "Name, ARN, region and source (created/existing) of every log bucket."
      cloudtrail  = module.logging.cloudtrail_bucket_name
      config      = module.logging.config_bucket_name
      guardduty   = module.logging.guardduty_bucket_name
      access_logs = module.logging.access_logs_bucket_name
      cost_report = try(module.cost_reporting[0].cur_bucket_name, null)

      bucket_arns = {
        cloudtrail  = try(module.cloudtrail[0].trail_arn, null)
        config      = module.logging.config_bucket_arn
        guardduty   = module.logging.guardduty_bucket_arn
        access_logs = module.logging.access_logs_bucket_arn
      }
    }

    config = {
      recorder_name         = one(module.config[*].recorder_name), description = "AWS Config recorder name (managed or existing). null if none."
      conformance_pack_name = try(module.config_compliance[0].conformance_pack_name, null), description = "Name of the baseline Config conformance pack, or null when it is off."
      aggregator_name       = try(module.config_compliance[0].aggregator_name, null), description = "Name of the organisation Config aggregator, or null when it is off."
    }

    macie = {
      enabled = length(module.macie) > 0, description = "true when Amazon Macie is enabled in this account."
    }

    tag_policy = {
      id = try(module.tag_policies[0].tag_policy_id, null), description = "ID of the organisation tag policy, or null when it is off."
    }

    access_analyzer = {
      arn = try(module.access_analyzer[0].analyzer_arn, null), description = "ARN of the IAM Access Analyzer, or null when it is off."
    }

    log_group = {
      cloudtrail = try(module.cloudtrail[0].log_group_name, var.existing_cloudtrail_log_group == "" ? null : var.existing_cloudtrail_log_group)
    }

    shared_services = {

      route53 = {
        zone_id     = module.dns.route53_zone_id, description = "Existing hosted zone ID. null if route53_domain_name is not set."
        domain_name = module.dns.route53_domain_name, description = "Existing domain name."
      }

      certificates = {
        regional   = module.dns.certificate_arn, description = "Regional certificate in the primary Region."
        cloudfront = module.dns.cloudfront_certificate_arn, description = "Certificate in us-east-1 for CloudFront."
      }

      monitoring = {
        topic_arn          = try(module.monitoring[0].alerts_topic_arn, null), description = "SNS topic for alerts from the Landing Zone monitoring dashboard."
        security_topic_arn = try(module.monitoring[0].alerts_topic_arn_us_east_1, null), description = "SNS topic for the us-east-1 security alarms."
        alarm_catalogue    = try(module.monitoring[0].alarm_catalogue, {}), description = "Every alarm the Landing Zone creates, by short name (name, arn, kind, region, topic_arn, scope). Consumers reference these and never create alarms, metric filters or alert policies."
      }

      ecr = {
        repositories = try(module.ecr[0].ecr_repository_urls, {}), description = "Shared ECR repository URLs by short name."
      }

      github_oidc = {
        provider_arn = try(module.github_oidc[0].github_oidc_provider_arn, null), description = "GitHub OIDC provider ARN. null when github_oidc_mode = disabled."
        role_arns    = try(module.github_oidc[0].role_arns, {}), description = "Optional GitHub Actions role ARNs."
      }
    }

    available_endpoint_services = concat(
      [
        for ep in values(module.networking_af_south_1.gateway_endpoint_services) : ep.service_name
      ],

      try(module.vpc_endpoints_af_south_1[0].service_names, []),

      try(module.vpc_endpoints_eu_west_1[0].service_names, [])
    )
  }
}
