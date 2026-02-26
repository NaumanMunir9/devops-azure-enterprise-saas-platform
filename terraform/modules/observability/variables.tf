variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "name_prefix" {
  type = string
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "alert_email" {
  description = "Email address for the monitoring action group."
  type        = string
}

variable "alert_webhook_url" {
  description = "Optional webhook URL (Slack, PagerDuty) for alert notifications."
  type        = string
  default     = ""
}

variable "health_check_url" {
  description = "Full URL to probe for availability tests. Only used when environment=prod."
  type        = string
  default     = ""
}

variable "enable_diagnostic_settings" {
  type    = bool
  default = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
