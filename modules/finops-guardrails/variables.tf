variable "environment" {
  type = string
}

variable "organization_name" {
  type = string
}

variable "alert_email" {
  type        = string
  description = "Address that receives budget, budget action and anomaly e-mails."

  validation {
    condition     = length(var.alert_email) > 0
    error_message = "finops-guardrails needs an e-mail address: set budget_alert_email or alert_email."
  }
}

variable "guardrails" {
  description = "One spend guardrail per OU. ou_id and ou_arn identify the OU; its member accounts are budgeted together."
  type = map(object({
    ou_id                    = string
    ou_arn                   = string
    monthly_limit_usd        = number
    action_threshold_percent = number
  }))
  default = {}
}

variable "approval_model" {
  type        = string
  description = "AUTOMATIC attaches the spend lock as soon as the threshold is crossed. MANUAL waits for an approver."
  default     = "AUTOMATIC"
}

variable "denied_actions" {
  type        = list(string)
  description = "Actions the spend lock denies. Resources that already exist keep running."
}

variable "exempt_principal_arns" {
  type        = list(string)
  description = "Principals the spend lock never blocks, so an administrator can always recover the account."
}

variable "enable_account_anomaly_monitor" {
  type        = bool
  description = "Per-account Cost Anomaly Detection monitor and daily e-mail (free)."
  default     = true
}

variable "anomaly_threshold_usd" {
  type        = number
  description = "Minimum absolute impact in USD before an anomaly e-mail is sent."
  default     = 5
}
