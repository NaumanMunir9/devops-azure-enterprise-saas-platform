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
  type = string
}

variable "cosmos_consistency_level" {
  type    = string
  default = "Session"
}

variable "enable_multi_region" {
  type    = bool
  default = false
}

variable "secondary_location" {
  type    = string
  default = "canadaeast"
}

variable "sql_sku" {
  type    = string
  default = "GP_Gen5_2"
}

variable "key_vault_sku" {
  type    = string
  default = "standard"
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
