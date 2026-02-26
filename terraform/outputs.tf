output "resource_group_name" {
  description = "Name of the main resource group for this environment."
  value       = azurerm_resource_group.main.name
}

output "resource_group_id" {
  description = "Resource ID of the main resource group."
  value       = azurerm_resource_group.main.id
}

# ─────────────────────────────────────────────────────────────────────────────
# App Services
# ─────────────────────────────────────────────────────────────────────────────
output "web_app_url" {
  description = "Default hostname for the Web App."
  value       = module.app_services.web_app_default_hostname
}

output "api_app_url" {
  description = "Default hostname for the Core API App."
  value       = module.app_services.api_app_default_hostname
}

output "web_app_staging_url" {
  description = "Staging slot hostname for the Web App (zero-downtime swap target)."
  value       = module.app_services.web_app_staging_hostname
}

output "api_app_staging_url" {
  description = "Staging slot hostname for the Core API (zero-downtime swap target)."
  value       = module.app_services.api_app_staging_hostname
}

output "function_app_url" {
  description = "Default hostname for the Function App."
  value       = module.app_services.function_app_default_hostname
}

output "app_service_plan_id" {
  description = "Resource ID of the App Service Plan."
  value       = module.app_services.app_service_plan_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Observability
# ─────────────────────────────────────────────────────────────────────────────
output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace resource ID."
  value       = module.observability.log_analytics_workspace_id
}

output "application_insights_app_id" {
  description = "Application Insights App ID (for querying via API)."
  value       = module.observability.application_insights_app_id
}

output "application_insights_instrumentation_key" {
  description = "Application Insights instrumentation key. Store in Key Vault — do not log."
  value       = module.observability.application_insights_instrumentation_key
  sensitive   = true
}

# ─────────────────────────────────────────────────────────────────────────────
# Data
# ─────────────────────────────────────────────────────────────────────────────
output "cosmos_db_endpoint" {
  description = "Cosmos DB account endpoint URL."
  value       = module.data.cosmos_db_endpoint
}

output "sql_server_fqdn" {
  description = "Azure SQL Server fully qualified domain name."
  value       = module.data.sql_server_fqdn
}

output "key_vault_uri" {
  description = "Key Vault URI. Used by apps to construct secret references."
  value       = module.data.key_vault_uri
}

output "storage_account_name" {
  description = "Blob Storage account name."
  value       = module.data.storage_account_name
}

# ─────────────────────────────────────────────────────────────────────────────
# Messaging
# ─────────────────────────────────────────────────────────────────────────────
output "service_bus_namespace_fqdn" {
  description = "Service Bus namespace fully qualified domain name."
  value       = module.messaging.service_bus_namespace_fqdn
}
