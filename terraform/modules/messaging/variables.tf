variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "name_prefix" {
  type = string
}

variable "service_bus_sku" {
  type    = string
  default = "Standard"
}

variable "key_vault_id" {
  description = "Key Vault resource ID — used to store SAS connection string as a secret."
  type        = string
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "enable_diagnostic_settings" {
  type    = bool
  default = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
