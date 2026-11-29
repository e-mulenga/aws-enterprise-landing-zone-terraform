variable "environment" {
  type = string
}

variable "organization_name" {
  type = string
}

variable "enable_sharing_with_organization" {
  type        = bool
  description = "Turn on RAM sharing with AWS Organizations (once per organisation, from the management account)."
  default     = true
}

variable "shares" {
  description = "Resource shares by name. principals are OU ARNs, the organisation ARN or account IDs. resource_arns must live in the Region of the provider passed to this module."
  type = map(object({
    resource_arns = list(string)
    principals    = list(string)
  }))
  default = {}
}
