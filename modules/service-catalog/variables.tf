variable "environment" {
  type = string
}

variable "organization_name" {
  type = string
}

variable "template_kms_key_arn" {
  type        = string
  description = "Customer managed key for the template bucket. null uses SSE-S3 (AES256)."
  default     = null
}

variable "share_with_ou_ids" {
  type        = list(string)
  description = "OU IDs the portfolio is shared with. Accounts vended into these OUs see the portfolio automatically. Empty = portfolio stays in this account."
  default     = []
}

variable "principal_role_patterns" {
  type        = list(string)
  description = "IAM role patterns allowed to launch products, for example the Identity Center DeveloperAccess roles. Patterns carry no account ID, so they also apply in accounts the portfolio is shared with."
  default     = []
}
