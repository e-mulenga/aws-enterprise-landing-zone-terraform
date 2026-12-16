# Alarm catalogue

**Rule: the Landing Zone is the only place that creates alarms.** Workload repositories read the catalogue from the Landing Zone outputs and create no `aws_cloudwatch_metric_alarm`, `aws_cloudwatch_composite_alarm` or `aws_cloudwatch_log_metric_filter` of their own. This keeps the number of alarms in the account small, predictable and visible in one place.

## Where to read it

Remote state output `Outputs`:

| Output | Content |
|---|---|
| `monitoring.alarm_catalogue` (also `shared_services.monitoring.alarm_catalogue`) | Every alarm by short name: `name`, `arn`, `kind`, `region`, `topic_arn`, `scope`, `description` |
| `monitoring.alarm_names` | All alarm names |
| `monitoring.alarm_inventory` | `total` and `by_region`, to watch the account limit |
| `monitoring.topic_arn` / `shared_services.monitoring.topic_arn` | Alert topic in the primary Region |
| `monitoring.security_topic_arn` | Alert topic in us-east-1 (CIS and federation alarms) |

A consumer checks that the keys it relies on exist (a Terraform precondition) and lists them in its own outputs. It creates nothing.

## The catalogue

| Key | Kind | Region | Watches | Fires when |
|---|---|---|---|---|
| `nat-port-allocation` | shared | primary | every NAT gateway | `ErrorPortAllocation` > 0 in 5 minutes |
| `dynamodb-throttled-requests` | shared | primary | every DynamoDB table | `ThrottledRequests` > 0 in 5 minutes |
| `alb-5xx` | shared | primary | every Application Load Balancer | 10 or more ELB 5xx in 5 minutes |
| `alb-unhealthy-hosts` | shared | primary | every target group | `UnHealthyHostCount` > 0 |
| `codebuild-failed-builds` | shared | primary | every CodeBuild project | `FailedBuilds` > 0 |
| `lambda-errors` | shared | primary | every Lambda function | `Errors` > 0 |
| `web-identity-failed` | federation | us-east-1 | CloudTrail | 5 or more failed `AssumeRoleWithWebIdentity` in 5 minutes |
| `web-identity-foreign-role` | federation | us-east-1 | CloudTrail | a Google identity assumed a role outside `<federation_role_prefix>-<env>-*` |
| `unauthorized-api-calls`, `root-login`, `console-signin-without-mfa`, `iam-policy-changes`, `cloudtrail-config-changes`, `s3-bucket-policy-changes`, `network-acl-changes`, `security-group-changes`, `kms-key-deletion` | cis | us-east-1 | CloudTrail | the matching event (needs `enable_security_alarms`) |

The `shared` alarms use CloudWatch Metrics Insights queries, so one alarm covers every matching resource in the Region, including resources that other repositories create later. They tell you that something matched; the alarm description names the metric and dimension to open to find which resource.

## Switches

`enable_shared_alarms`, `disabled_shared_alarms` (a list of keys), `enable_federation_alarms`, `federation_role_prefix`, `enable_security_alarms`.

## Adding an alarm

1. Add an entry to `local.shared_alarms` in `modules/monitoring/catalogue.tf` (or a metric filter for log-based alarms).
2. Apply the Landing Zone. The new key appears in `monitoring.alarm_catalogue`.
3. The consuming repository adds the key to its list of required alarms. It does not create the alarm.

## Checking a repository

```bash
scripts/find-local-alarms.sh ../some-repository          # exit 1 and a list if it creates alarms
scripts/find-local-alarms.sh ../some-repository --strict # also EventBridge rules and uptime checks
```

## Migrating a repository that has its own alarms

1. Apply this Landing Zone: the catalogue alarms exist beside the old ones, so there is no coverage gap.
2. Remove the alarm resources from the repository, add the catalogue check, apply it. Its old alarms are destroyed.
3. If you are already at an alarm limit, do step 2 first (the old alarms go, coverage pauses), then step 1.

## Limits and costs

- Standard alarms are about USD 0.10 per month each. Alarms on Metrics Insights queries are priced differently: check the CloudWatch pricing page before enabling many.
- Alarms that must exist in the DR Region (for example a NAT placed in eu-west-1) are not in the catalogue yet: the catalogue is primary Region plus us-east-1. Ask for a DR entry rather than creating one in the workload repository.
- `monitoring.alarm_inventory.total` is the number of alarms this Landing Zone creates. Alarms from repositories that have not been migrated yet are not counted: find them with `scripts/find-local-alarms.sh`.
