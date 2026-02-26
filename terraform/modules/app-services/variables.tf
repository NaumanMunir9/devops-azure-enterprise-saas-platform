variable "resource_group_name" {
  description = "Name of the resource group to deploy into."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "name_prefix" {
  description = "Resource name prefix (e.g. saas-prod)."
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev / qa / uat / demo / prod)."
  type        = string
}

variable "app_service_sku" {
  description = "App Service Plan SKU."
  type        = string
  default     = "P1v3"
}

variable "app_service_instances" {
  description = "Number of App Service Plan instances."
  type        = number
  default     = 1
}

variable "key_vault_id" {
  description = "Resource ID of the Key Vault — used for RBAC assignment."
  type        = string
}

variable "key_vault_uri" {
  description = "URI of the Key Vault — used to construct @Microsoft.KeyVault() app setting references."
  type        = string
}

variable "application_insights_key" {
  description = "Application Insights instrumentation key."
  type        = string
  sensitive   = true
}

variable "application_insights_connection" {
  description = "Application Insights connection string (preferred over instrumentation key)."
  type        = string
  sensitive   = true
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics Workspace resource ID for diagnostic settings."
  type        = string
}

variable "enable_diagnostic_settings" {
  description = "Whether to create diagnostic settings forwarding logs to Log Analytics."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags to apply to all resources."
  type        = map(string)
  default     = {}
}
