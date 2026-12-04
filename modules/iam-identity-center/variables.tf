variable "environment" {
  type        = string
  description = "Deployment environment: dev | test | prod."

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "organization_name" {
  type        = string
  description = "Organization name used as a resource name prefix (used in resource naming)."

  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.organization_name))
    error_message = "organization_name must be 3-30 lowercase alphanumeric characters or hyphens."
  }
}

variable "accounts" {
  type    = map(string)
  default = {}
}

variable "developer_account_keys" {
  type        = list(string)
  default     = ["development"]
  description = "Keys of var.accounts where the Developers group gets DeveloperAccess."
}

variable "custom_permission_sets" {
  description = "Map of custom permission sets to create. Each key becomes the permission set name."
  type = map(object({
    description      = string
    session_duration = optional(string, "PT8H")
    managed_policies = optional(list(string), [])
    inline_policy    = optional(string, null)
    tags             = optional(map(string), {})
  }))
  default = {}
}

variable "admin_group_name" {
  description = "Name of the IAM Identity Center administrator group."
  type        = string
  default     = "Administrators"
}

variable "entra_group_assignments" {
  description = <<-EOT
    Entra groups (synchronised to Identity Center by SCIM) assigned to permission sets.
    Key: free-form assignment name.
    group_display_name: the group's display name in Identity Center (same as in Entra).
    permission_set: AdministratorAccess, ReadOnlyAccess, DeveloperAccess, SecurityAuditorAccess or a custom permission set name.
    account_keys: keys of the Landing Zone account map (security, logging, shared_services, development, production); at least one.
  EOT
  type = map(object({
    group_display_name = string
    permission_set     = string
    account_keys       = list(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for a in values(var.entra_group_assignments) : length(a.group_display_name) > 0 && length(a.account_keys) > 0])
    error_message = "Every assignment needs a group_display_name and at least one account key."
  }
}

variable "enable_iam_saml_fallback" {
  description = "Create the legacy IAM SAML provider and boundary-capped roles for Entra. Off by default."
  type        = bool
  default     = false
}

variable "saml_metadata_document" {
  description = "Contents of the Entra Federation Metadata XML. Used only when the fallback is on."
  type        = string
  default     = ""
  sensitive   = true
}

variable "saml_fallback_session_seconds" {
  description = "Maximum session duration of the fallback roles."
  type        = number
  default     = 3600

  validation {
    condition     = var.saml_fallback_session_seconds >= 3600 && var.saml_fallback_session_seconds <= 43200
    error_message = "IAM requires a maximum session between 3600 and 43200 seconds."
  }
}

variable "approved_regions" {
  description = "Regions the fallback roles may call. Calls elsewhere are denied by the permission boundary."
  type        = list(string)
  default     = ["af-south-1", "eu-west-1", "us-east-1"]
}

variable "management_account_id" {
  description = "ID of the management account. When set, the key \"management\" can be used in the account keys below and in entra_group_assignments. BillingViewer needs it to see consolidated billing."
  type        = string
  default     = ""
}

variable "platform_engineer_account_keys" {
  description = "Keys of var.accounts where the PlatformEngineers group gets PlatformEngineer. Production is deployed through the pipeline, so it is not listed by default."
  type        = list(string)
  default     = ["shared_services", "development"]
}

variable "billing_viewer_account_keys" {
  description = "Account keys where the BillingViewers group gets BillingViewer. \"management\" requires management_account_id."
  type        = list(string)
  default     = ["management"]
}
