variable "environment" {
  type = string
}

variable "organization_name" {
  type = string
}

variable "log_retention_days" {
  type        = number
  description = "Retention of the Session Manager session log group."
  default     = 90
}

variable "log_kms_key_arn" {
  type        = string
  description = "Customer managed key for the session log group. null keeps the CloudWatch Logs default encryption."
  default     = null
}

variable "idle_session_timeout_minutes" {
  type        = number
  description = "Minutes of inactivity before Session Manager ends a session."
  default     = 20

  validation {
    condition     = var.idle_session_timeout_minutes >= 1 && var.idle_session_timeout_minutes <= 60
    error_message = "idle_session_timeout_minutes must be between 1 and 60."
  }
}

variable "enable_default_host_management" {
  type        = bool
  description = "Default Host Management Configuration: instances become managed nodes without an instance profile. Applies to every instance in this account and Region that uses IMDSv2."
  default     = false
}

variable "parameters" {
  description = "Standard-tier Parameter Store parameters published under /<organization>/<environment>/. Keys are relative paths such as network/primary/vpc-id. Never put secrets here."
  type = map(object({
    value       = string
    type        = optional(string, "String")
    description = optional(string, "Landing Zone configuration value")
  }))
  default = {}

  validation {
    condition     = alltrue([for p in values(var.parameters) : contains(["String", "StringList"], p.type)])
    error_message = "Parameter type must be String or StringList. Secrets belong in AWS Secrets Manager."
  }
}
