output "share_arns" {
  description = "Resource share ARNs by share name."
  value       = { for k, s in aws_ram_resource_share.this : k => s.arn }
}
