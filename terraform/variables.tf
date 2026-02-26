variable "environment" {
  description = "Deployment environment. Controls resource sizing and feature flags."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "uat", "demo", "prod"], var.environment)
    error_message = "environment must be one of: dev, qa, uat, demo, prod"
  }
}

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "canadacentral"
}

variable "resource_prefix" {
  description = "Short prefix prepended to all resource names. Keep ≤6 chars."
  type        = string
  default     = "saas"

  validation {
    condition     = length(var.resource_prefix) <= 6
    error_message = "resource_prefix must be 6 characters or fewer to stay within Azure naming limits."
  }
}

variable "app_service_sku" {
  description = "App Service Plan SKU. Use P1v3 for dev/qa, P2v3 for uat/demo, P3v3 for prod."
  type        = string
  default     = "P1v3"

  validation {
    condition     = contains(["P1v3", "P2v3", "P3v3"], var.app_service_sku)
    error_message = "app_service_sku must be P1v3, P2v3, or P3v3 (Premium v3 required for VNet integration + staging slots)."
  }
}

variable "app_service_instances" {
  description = "Number of App Service Plan instances. Min 1 for dev, ≥2 for prod."
  type        = number
  default     = 1

  validation {
    condition     = var.app_service_instances >= 1 && var.app_service_instances <= 10
    error_message = "app_service_instances must be between 1 and 10."
  }
}

variable "cosmos_consistency_level" {
  description = "Cosmos DB consistency level."
  type        = string
  default     = "Session"

  validation {
    condition = contains([
      "Eventual", "ConsistentPrefix", "Session", "BoundedStaleness", "Strong"
    ], var.cosmos_consistency_level)
    error_message = "Invalid Cosmos DB consistency level."
  }
}

variable "enable_cosmos_multi_region" {
  description = "Enable Cosmos DB geo-replication. Production only — adds ~$200/month."
  type        = bool
  default     = false
}

variable "cosmos_secondary_location" {
  description = "Secondary Azure region for Cosmos DB geo-replication. Only used when enable_cosmos_multi_region=true."
  type        = string
  default     = "canadaeast"
}

variable "sql_sku" {
  description = "Azure SQL Database SKU."
  type        = string
  default     = "GP_Gen5_2"

  validation {
    condition     = can(regex("^(Basic|S[0-9]|P[0-9]|GP_Gen5_[0-9]+|BC_Gen5_[0-9]+)$", var.sql_sku))
    error_message = "Invalid SQL SKU format."
  }
}

variable "key_vault_sku" {
  description = "Key Vault SKU. Use standard unless HSM protection is required."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["standard", "premium"], var.key_vault_sku)
    error_message = "key_vault_sku must be standard or premium."
  }
}

variable "service_bus_sku" {
  description = "Service Bus Namespace SKU. Standard supports topics; Basic does not."
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.service_bus_sku)
    error_message = "service_bus_sku must be Basic, Standard, or Premium."
  }
}

variable "vnet_address_space" {
  description = "Address space for the VNet. Each environment uses its own non-overlapping CIDR."
  type        = string
  default     = "10.0.0.0/16"
}

variable "alert_email" {
  description = "Email address for Azure Monitor alert action group."
  type        = string
}

variable "alert_webhook_url" {
  description = "Optional webhook URL for alert notifications (Slack, PagerDuty, etc.)."
  type        = string
  default     = ""
}

variable "enable_diagnostic_settings" {
  description = "Forward all resource diagnostic logs to Log Analytics. Always true in prod."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags to merge with the standard tag set."
  type        = map(string)
  default     = {}
}
