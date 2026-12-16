# ============================================================
# Shared alarm catalogue
# ============================================================
# The Landing Zone is the ONLY place that creates alarms. Workload repositories read the catalogue
# from the Landing Zone output (monitoring.alarm_catalogue) and never create alarms, metric filters or
# alert policies of their own: that keeps the number of alarms in the account small and predictable.
#
# Service-wide alarms use CloudWatch Metrics Insights queries. One alarm watches every matching resource
# in the Region (every NAT gateway, every DynamoDB table, ...), including resources created later by
# other repositories, so those repositories need no alarm at all.
# Federation alarms use CloudTrail metric filters (like the CIS alarms above), in us-east-1.
# See docs/ALARM-CATALOGUE.md.

locals {
  shared_alarms = {
    "nat-port-allocation" = {
      description = "A NAT gateway could not allocate a source port (too many connections to one destination). Find the gateway with the ErrorPortAllocation metric by NatGatewayId."
      query       = "SELECT SUM(ErrorPortAllocation) FROM SCHEMA(\"AWS/NATGateway\", NatGatewayId)"
      comparison  = "GreaterThanThreshold"
      threshold   = 0
      period      = 300
      severity    = "MEDIUM"
      scope       = "every NAT gateway in the primary Region"
    }
    "dynamodb-throttled-requests" = {
      description = "DynamoDB requests were throttled on at least one table. Check ThrottledRequests by TableName and Operation."
      query       = "SELECT SUM(ThrottledRequests) FROM SCHEMA(\"AWS/DynamoDB\", TableName, Operation)"
      comparison  = "GreaterThanThreshold"
      threshold   = 0
      period      = 300
      severity    = "MEDIUM"
      scope       = "every DynamoDB table in the primary Region"
    }
    "alb-5xx" = {
      description = "Application Load Balancers returned 10 or more 5xx errors in five minutes. Check HTTPCode_ELB_5XX_Count by LoadBalancer."
      query       = "SELECT SUM(HTTPCode_ELB_5XX_Count) FROM SCHEMA(\"AWS/ApplicationELB\", LoadBalancer)"
      comparison  = "GreaterThanOrEqualToThreshold"
      threshold   = 10
      period      = 300
      severity    = "MEDIUM"
      scope       = "every Application Load Balancer in the primary Region"
    }
    "alb-unhealthy-hosts" = {
      description = "A load balancer target group has unhealthy targets. Check UnHealthyHostCount by LoadBalancer and TargetGroup."
      query       = "SELECT MAX(UnHealthyHostCount) FROM SCHEMA(\"AWS/ApplicationELB\", LoadBalancer, TargetGroup)"
      comparison  = "GreaterThanThreshold"
      threshold   = 0
      period      = 300
      severity    = "MEDIUM"
      scope       = "every Application Load Balancer target group in the primary Region"
    }
    "codebuild-failed-builds" = {
      description = "A CodeBuild project had a failed build. Check FailedBuilds by ProjectName (includes the image promotion job)."
      query       = "SELECT SUM(FailedBuilds) FROM SCHEMA(\"AWS/CodeBuild\", ProjectName)"
      comparison  = "GreaterThanThreshold"
      threshold   = 0
      period      = 300
      severity    = "LOW"
      scope       = "every CodeBuild project in the primary Region"
    }
    "lambda-errors" = {
      description = "A Lambda function returned errors. Check Errors by FunctionName."
      query       = "SELECT SUM(Errors) FROM SCHEMA(\"AWS/Lambda\", FunctionName)"
      comparison  = "GreaterThanThreshold"
      threshold   = 0
      period      = 300
      severity    = "LOW"
      scope       = "every Lambda function in the primary Region"
    }
  }

  enabled_shared_alarms = var.enable_shared_alarms ? { for k, v in local.shared_alarms : k => v if !contains(var.disabled_shared_alarms, k) } : {}

  federation_prefix = "${var.federation_role_prefix}-${var.environment}"
  federation_alarms = {
    "web-identity-failed" = {
      pattern     = "{ ($.eventSource = \"sts.amazonaws.com\") && ($.eventName = \"AssumeRoleWithWebIdentity\") && ($.errorCode = \"*\") }"
      description = "Failed AssumeRoleWithWebIdentity calls (bad token, wrong subject or audience). Check the Landing Zone CloudTrail log group."
      threshold   = 5
      severity    = "MEDIUM"
    }
    "web-identity-foreign-role" = {
      pattern     = "{ ($.eventName = \"AssumeRoleWithWebIdentity\") && ($.userIdentity.identityProvider = \"accounts.google.com\") && ($.requestParameters.roleArn != \"*:role/${local.federation_prefix}-*\") && ($.errorCode NOT EXISTS) }"
      description = "A Google identity assumed an IAM role outside the trust federation. Review that role's trust policy immediately."
      threshold   = 1
      severity    = "HIGH"
    }
  }

  active_federation_alarms = var.enable_federation_alarms && var.cloudtrail_log_group != "" ? local.federation_alarms : {}
}

resource "aws_cloudwatch_metric_alarm" "shared" {
  for_each = local.enabled_shared_alarms

  alarm_name          = "${var.organization_name}-${var.environment}-${each.key}"
  alarm_description   = each.value.description
  comparison_operator = each.value.comparison
  threshold           = each.value.threshold
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  metric_query {
    id          = "q1"
    expression  = each.value.query
    period      = each.value.period
    return_data = true
  }

  tags = { Severity = each.value.severity, Catalogue = "shared" }
}

resource "aws_cloudwatch_log_metric_filter" "federation" {
  for_each = local.active_federation_alarms

  provider = aws.us_east_1

  name           = "${var.organization_name}-${var.environment}-${each.key}"
  pattern        = each.value.pattern
  log_group_name = var.cloudtrail_log_group

  metric_transformation {
    name          = "${var.organization_name}-${var.environment}-${each.key}"
    namespace     = "LandingZone/Federation"
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "federation" {
  for_each = local.active_federation_alarms

  provider = aws.us_east_1

  alarm_name          = "${var.organization_name}-${var.environment}-${each.key}"
  alarm_description   = each.value.description
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "${var.organization_name}-${var.environment}-${each.key}"
  namespace           = "LandingZone/Federation"
  period              = 300
  statistic           = "Sum"
  threshold           = each.value.threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts_us_east_1.arn]

  tags = { Severity = each.value.severity, Catalogue = "federation" }

  depends_on = [aws_cloudwatch_log_metric_filter.federation]
}

# ---- What other repositories read -----------------------------------------------------------------
locals {
  alarm_catalogue = merge(
    {
      for k, a in aws_cloudwatch_metric_alarm.alarms : k => {
        name        = a.alarm_name
        arn         = a.arn
        kind        = "cis"
        region      = "us-east-1"
        topic_arn   = aws_sns_topic.alerts_us_east_1.arn
        scope       = "CloudTrail events in this account"
        description = a.alarm_description
      }
    },
    {
      for k, a in aws_cloudwatch_metric_alarm.federation : k => {
        name        = a.alarm_name
        arn         = a.arn
        kind        = "federation"
        region      = "us-east-1"
        topic_arn   = aws_sns_topic.alerts_us_east_1.arn
        scope       = "AssumeRoleWithWebIdentity events in the CloudTrail log group"
        description = a.alarm_description
      }
    },
    {
      for k, a in aws_cloudwatch_metric_alarm.shared : k => {
        name        = a.alarm_name
        arn         = a.arn
        kind        = "shared"
        region      = var.aws_region
        topic_arn   = aws_sns_topic.alerts.arn
        scope       = local.enabled_shared_alarms[k].scope
        description = a.alarm_description
      }
    },
  )

  alarm_regions = distinct([for a in values(local.alarm_catalogue) : a.region])
}
