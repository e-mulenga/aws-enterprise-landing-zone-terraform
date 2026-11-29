# ============================================================
# Module: service-catalog - self-service, pre-approved products
# ============================================================
# Pairs with account-vending: share the portfolio with an OU and every account vended into it can launch the same
# compliant products without holding the permissions to build them by hand.
#   * Portfolio "<org>-<env>-approved-products" with two CloudFormation products: a private S3 bucket and an
#     encrypted SQS queue (templates/). Add products by adding a template and an entry in local.products.
#   * Launch constraint: products run as a launch role that can only create resources named sc-* , so a developer
#     who may launch a product still cannot create anything else with it.
#   * Principals: IAM role patterns (Identity Center roles) instead of account IDs, so shared accounts work unchanged.
# Service Catalog keeps its own copy of each template when a product is created, so the template bucket is only a
# staging area. New product versions are added with aws_servicecatalog_provisioning_artifact.
# Shared accounts need a role with the same name as the launch role (LocalRoleName) before they can launch.
# Cost: Service Catalog is free to use; you pay for the resources a launched product creates.
# Region check: AWS Service Catalog is listed for af-south-1 and eu-west-1
# (docs.aws.amazon.com/general/latest/gr/servicecatalog.html, checked 2026-11-28), so no Ireland alias is used.
# ============================================================

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  prefix         = "${var.organization_name}-${var.environment}"
  launch_role    = "${local.prefix}-sc-launch"
  template_files = fileset("${path.module}/templates", "*.yaml")

  products = {
    private-s3-bucket = {
      name        = "Private S3 bucket"
      description = "Encrypted, versioned S3 bucket with public access blocked and TLS enforced."
      template    = "private-s3-bucket.yaml"
    }
    encrypted-sqs-queue = {
      name        = "Encrypted SQS queue"
      description = "SQS queue with server-side encryption and a dead-letter queue."
      template    = "encrypted-sqs-queue.yaml"
    }
  }
}

# ---- Template staging bucket --------------------------------
resource "aws_s3_bucket" "templates" {
  bucket = "${local.prefix}-sc-templates-${data.aws_caller_identity.current.account_id}"

  tags = { Name = "${local.prefix}-sc-templates" }
}

resource "aws_s3_bucket_public_access_block" "templates" {
  bucket = aws_s3_bucket.templates.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "templates" {
  bucket = aws_s3_bucket.templates.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "templates" {
  bucket = aws_s3_bucket.templates.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "templates" {
  bucket = aws_s3_bucket.templates.id

  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.template_kms_key_arn == null ? "AES256" : "aws:kms"
      kms_master_key_id = var.template_kms_key_arn
    }
  }
}

data "aws_iam_policy_document" "templates_tls" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.templates.arn, "${aws_s3_bucket.templates.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "templates" {
  bucket = aws_s3_bucket.templates.id
  policy = data.aws_iam_policy_document.templates_tls.json

  depends_on = [aws_s3_bucket_public_access_block.templates]
}

resource "aws_s3_object" "template" {
  for_each = local.template_files

  bucket = aws_s3_bucket.templates.id
  key    = "products/${each.value}"
  source = "${path.module}/templates/${each.value}"
  etag   = filemd5("${path.module}/templates/${each.value}")

  depends_on = [aws_s3_bucket_server_side_encryption_configuration.templates]
}

# ---- Launch role --------------------------------------------
data "aws_iam_policy_document" "launch_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["servicecatalog.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "launch" {
  statement {
    sid = "ManageProductStacks"
    actions = [
      "cloudformation:CreateStack",
      "cloudformation:DeleteStack",
      "cloudformation:DescribeStackEvents",
      "cloudformation:DescribeStacks",
      "cloudformation:GetTemplateSummary",
      "cloudformation:SetStackPolicy",
      "cloudformation:UpdateStack",
      "cloudformation:ValidateTemplate",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:cloudformation:*:*:stack/SC-*/*"]
  }

  statement {
    sid       = "ReadProductTemplates"
    actions   = ["s3:GetObject"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "s3:ExistingObjectTag/servicecatalog:provisioning"
      values   = ["true"]
    }
  }

  statement {
    sid = "CreateOnlyScBuckets"
    actions = [
      "s3:CreateBucket",
      "s3:DeleteBucket",
      "s3:DeleteBucketPolicy",
      "s3:GetBucketPolicy",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketTagging",
      "s3:GetBucketVersioning",
      "s3:GetEncryptionConfiguration",
      "s3:ListBucket",
      "s3:PutBucketOwnershipControls",
      "s3:PutBucketPolicy",
      "s3:PutBucketPublicAccessBlock",
      "s3:PutBucketTagging",
      "s3:PutBucketVersioning",
      "s3:PutEncryptionConfiguration",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::sc-*"]
  }

  statement {
    sid = "CreateOnlyScQueues"
    actions = [
      "sqs:CreateQueue",
      "sqs:DeleteQueue",
      "sqs:GetQueueAttributes",
      "sqs:SetQueueAttributes",
      "sqs:TagQueue",
      "sqs:UntagQueue",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:sqs:*:*:sc-*"]
  }
}

resource "aws_iam_role" "launch" {
  name               = local.launch_role
  assume_role_policy = data.aws_iam_policy_document.launch_assume.json

  tags = { Name = local.launch_role }
}

resource "aws_iam_role_policy" "launch" {
  name   = "approved-products"
  role   = aws_iam_role.launch.id
  policy = data.aws_iam_policy_document.launch.json
}

# ---- Portfolio, products, constraints ------------------------
resource "aws_servicecatalog_portfolio" "approved" {
  name          = "${local.prefix}-approved-products"
  description   = "Pre-approved, compliant products for self-service."
  provider_name = var.organization_name

  tags = { Name = "${local.prefix}-approved-products" }
}

resource "aws_servicecatalog_product" "this" {
  for_each = local.products

  name        = each.value.name
  owner       = var.organization_name
  description = each.value.description
  type        = "CLOUD_FORMATION_TEMPLATE"

  provisioning_artifact_parameters {
    name         = "v1"
    description  = "Initial version"
    type         = "CLOUD_FORMATION_TEMPLATE"
    template_url = "https://${aws_s3_bucket.templates.bucket_regional_domain_name}/${aws_s3_object.template[each.value.template].key}"
  }

  tags = { Name = each.value.name }
}

resource "aws_servicecatalog_product_portfolio_association" "this" {
  for_each = local.products

  portfolio_id = aws_servicecatalog_portfolio.approved.id
  product_id   = aws_servicecatalog_product.this[each.key].id
}

resource "aws_servicecatalog_constraint" "launch" {
  for_each = local.products

  portfolio_id = aws_servicecatalog_portfolio.approved.id
  product_id   = aws_servicecatalog_product.this[each.key].id
  type         = "LAUNCH"
  description  = "Launch products with the restricted launch role."
  parameters   = jsonencode({ LocalRoleName = aws_iam_role.launch.name })

  depends_on = [aws_servicecatalog_product_portfolio_association.this, aws_iam_role_policy.launch]
}

resource "aws_servicecatalog_principal_portfolio_association" "this" {
  for_each = toset(var.principal_role_patterns)

  portfolio_id   = aws_servicecatalog_portfolio.approved.id
  principal_arn  = each.value
  principal_type = "IAM_PATTERN"
}

# ---- Share with Organizational Units -------------------------
# Trusted access for Service Catalog is an organisation-wide setting. Destroying it ends every organisation share.
resource "aws_servicecatalog_organizations_access" "this" {
  count = length(var.share_with_ou_ids) > 0 ? 1 : 0

  enabled = true
}

resource "aws_servicecatalog_portfolio_share" "ou" {
  for_each = toset(var.share_with_ou_ids)

  portfolio_id     = aws_servicecatalog_portfolio.approved.id
  principal_id     = each.value
  type             = "ORGANIZATIONAL_UNIT"
  share_principals = true

  depends_on = [aws_servicecatalog_organizations_access.this]
}
