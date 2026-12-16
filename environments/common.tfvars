# ============================================================
# Shared posture: applied to dev, test AND prod by scripts/tf.sh.
# Same controls everywhere; only identity (account e-mails, CIDRs, budget) differs per environment.
# Cost rule: anything that bills per hour stays off until a workload needs it.
# ============================================================

# Primary Workload Region    : af-south-1
# Secondary/DR Region        : eu-west-1
# Global Services Region     : us-east-1

aws_region      = "af-south-1"
allowed_regions = ["af-south-1", "eu-west-1", "us-east-1"]

# ---- Encryption: one strategy for every environment ----
# AWS managed keys cost nothing. Set false to create the five shared CMKs (USD 1/month each, per environment).
use_aws_managed_keys    = true
key_rotation_enabled    = true
dr_kms_replicas_enabled = false # USD 1 per replica per month; only with customer managed keys

# ---- Governance ----
enable_scp               = true
ou_scps                  = {}
enable_identity_center   = true
enable_ai_governance     = true
create_member_accounts   = true
enable_finops_guardrails = true
enable_resource_sharing  = true
enable_ssm_baseline      = true
enable_service_catalog   = true

# ---- Detective controls (existing org-level services are adopted, not recreated) ----
enable_cloudtrail              = true
is_organization_trail          = true
cloudtrail_data_events_enabled = false
cloudtrail_insights_enabled    = false
enable_config                  = true
config_recording_frequency     = "DAILY"
config_rule_set                = "core"
guardduty_enabled              = true
securityhub_enabled            = true
securityhub_standards          = ["fsbp"]
enable_access_analyzer         = true  # free
enable_config_aggregator       = false # free, needs the management or delegated administrator account
enable_config_conformance_pack = false # USD 0.001 per rule evaluation
enable_inspector               = false # billed per scanned image, function or instance
enable_macie                   = false # billed per bucket and per GB inspected
enable_tag_policy              = true  # free; enable the TAG_POLICY type on the root first

# ---- Retention (lower = cheaper) ----
log_archive_expiry_days = 730
access_log_expiry_days  = 90
log_retention_days      = 90

# ---- Backup ----
enable_backup                 = true
backup_daily_retention_days   = 7
backup_weekly_retention_days  = 28
backup_monthly_retention_days = 0
backup_cross_region_copy      = false
backup_enable_vault_lock      = false

# ---- Networking: NAT and interface endpoints are the big fixed costs, so they are off ----
enable_nat_gateway_primary                   = false
enable_nat_gateway_dr                        = false
single_nat_gateway                           = true
gateway_endpoints                            = ["s3", "dynamodb"]
enable_interface_endpoints_primary           = false
enable_interface_endpoints_dr                = false
interface_endpoint_az_count                  = 1
restrict_interface_endpoints_to_organization = true

# ---- Flow logs: denied traffic only, to S3 ----
enable_vpc_flow_logs_primary = true
enable_vpc_flow_logs_dr      = false
vpc_flow_logs_destination    = "s3"
vpc_flow_logs_traffic_type   = "REJECT"

# ---- Monitoring ----
enable_monitoring             = true
enable_security_alarms        = true
enable_cost_anomaly_detection = true

# ----- Storage ----
s3_versioning_enabled = true

# ---- Other ----
create_acm_certificates = true
enable_ecr              = true
ecr_keep_last_images    = 10
github_oidc_mode        = "create"
route53_domain_name     = "yourdomain@example.com"
alert_email             = "cloudteam@example.com"

# ---- GitHub Actions roles (one per portfolio repository) ----
# Each entry creates one IAM role trusted only for that repository's listed branches and GitHub
# environments. The ARNs are exported in the github_oidc_role_arns output, keyed by the name below.
# Role name: <organization_name>-<environment>-gha-<key>
github_oidc_repositories = {
  platform = {
    repository   = "github-profile-name/github-portfolio" # replace with your github details for role creation
    branches     = ["main"]
    environments = ["dev", "test", "prod"]
    # Scoped CI and deploy permissions. Tighten the resources with the pipeline_permission_targets
    # output of the platform repository once its services exist.
    inline_policy_json = <<-POLICY
        {
          "Version": "2012-10-17",
          "Statement": [
            {
              "Sid": "EcrLogin",
              "Effect": "Allow",
              "Action": "ecr:GetAuthorizationToken",
              "Resource": "*"
            },
            {
              "Sid": "EcrPush",
              "Effect": "Allow",
              "Action": [
                "ecr:BatchCheckLayerAvailability",
                "ecr:CompleteLayerUpload",
                "ecr:InitiateLayerUpload",
                "ecr:PutImage",
                "ecr:UploadLayerPart",
                "ecr:BatchGetImage",
                "ecr:GetDownloadUrlForLayer"
              ],
              "Resource": "arn:aws:ecr:*:*:repository/*"
            },
            {
              "Sid": "EcsDeploy",
              "Effect": "Allow",
              "Action": [
                "ecs:RegisterTaskDefinition",
                "ecs:DescribeTaskDefinition",
                "ecs:DescribeServices",
                "ecs:UpdateService"
              ],
              "Resource": "*"
            },
            {
              "Sid": "PassTaskRolesToEcsOnly",
              "Effect": "Allow",
              "Action": "iam:PassRole",
              "Resource": "arn:aws:iam::*:role/*",
              "Condition": { "StringEquals": { "iam:PassedToService": "ecs-tasks.amazonaws.com" } }
            }
          ]
        }
      POLICY
  }
}

# ---- Microsoft Entra ID federation (Identity Center, groups synchronised by SCIM) ----
# Uncomment after the Entra groups have synchronised into Identity Center (the lookup fails if a group
# does not exist yet). Permission sets are personas: LandingZoneAdmin, PlatformEngineer, SecurityEngineer,
# ReadOnly, BillingViewer, ApplicationDeveloper. account_keys: security, logging, shared_services,
# development, production, management. Administrator access goes to a group managed by Entra PIM for Groups.
# entra_group_assignments = {
#   auditors = {
#     group_display_name = "aws-readonly"
#     permission_set     = "ReadOnly"
#     account_keys       = ["security", "logging", "shared_services", "development", "production"]
#   }
#   developers = {
#     group_display_name = "aws-developers"
#     permission_set     = "ApplicationDeveloper"
#     account_keys       = ["development"]
#   }
#   platform-engineers = {
#     group_display_name = "aws-platform-engineers"
#     permission_set     = "PlatformEngineer"
#     account_keys       = ["shared_services", "development"]
#   }
#   security-engineers = {
#     group_display_name = "aws-security-engineers"
#     permission_set     = "SecurityEngineer"
#     account_keys       = ["security", "logging", "shared_services", "development", "production"]
#   }
#   finops = {
#     group_display_name = "aws-finops"
#     permission_set     = "BillingViewer"
#     account_keys       = ["management"]
#   }
#   admins = {
#     group_display_name = "aws-admins-pim"
#     permission_set     = "LandingZoneAdmin"
#     account_keys       = ["development", "production"]
#   }
# }
entra_group_assignments  = {}
enable_iam_saml_fallback = false # legacy IAM SAML roles; needs entra_saml_metadata_path

# ---- Shared alarm catalogue (docs/ALARM-CATALOGUE.md) ----
# The Landing Zone creates every alarm; other repositories read monitoring.alarm_catalogue and create none.
enable_shared_alarms     = true
disabled_shared_alarms   = []   # for example ["lambda-errors"] to save alarms
enable_federation_alarms = true # needs the CloudTrail log group
federation_role_prefix   = "xcloud"
