output "app_service_plan_id" {
  description = "Resource ID of the App Service Plan."
  value       = azurerm_service_plan.main.id
}

output "web_app_id" {
  description = "Resource ID of the Web App."
  value       = azurerm_linux_web_app.web.id
}

output "web_app_default_hostname" {
  description = "Default hostname for the Web App."
  value       = azurerm_linux_web_app.web.default_hostname
}

output "web_app_staging_hostname" {
  description = "Staging slot hostname for the Web App."
  value       = azurerm_linux_web_app_slot.web_staging.default_hostname
}

output "api_app_id" {
  description = "Resource ID of the Core API App."
  value       = azurerm_linux_web_app.api.id
}

output "api_app_default_hostname" {
  description = "Default hostname for the Core API App."
  value       = azurerm_linux_web_app.api.default_hostname
}

output "api_app_staging_hostname" {
  description = "Staging slot hostname for the Core API."
  value       = azurerm_linux_web_app_slot.api_staging.default_hostname
}

output "function_app_id" {
  description = "Resource ID of the Function App."
  value       = azurerm_linux_function_app.main.id
}

output "function_app_default_hostname" {
  description = "Default hostname for the Function App."
  value       = azurerm_linux_function_app.main.default_hostname
}

output "managed_identity_id" {
  description = "Resource ID of the shared user-assigned managed identity."
  value       = azurerm_user_assigned_identity.app.id
}

output "managed_identity_principal_id" {
  description = "Principal ID of the managed identity (for additional RBAC assignments)."
  value       = azurerm_user_assigned_identity.app.principal_id
}
