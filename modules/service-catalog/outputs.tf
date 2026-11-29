output "portfolio_id" {
  description = "Service Catalog portfolio ID."
  value       = aws_servicecatalog_portfolio.approved.id
}

output "product_ids" {
  description = "Product IDs by product key."
  value       = { for k, p in aws_servicecatalog_product.this : k => p.id }
}

output "launch_role_name" {
  description = "Launch role name. Shared accounts need a role with this name before they can launch products."
  value       = aws_iam_role.launch.name
}

output "template_bucket_name" {
  description = "Staging bucket for product templates."
  value       = aws_s3_bucket.templates.id
}
