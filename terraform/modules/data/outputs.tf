output "key_vault_id" {
  description = "Resource ID of the Key Vault."
  value       = azurerm_key_vault.main.id
}

output "key_vault_uri" {
  description = "Key Vault URI. Used for @Microsoft.KeyVault() app setting references."
  value       = azurerm_key_vault.main.vault_uri
}

output "cosmos_db_id" {
  description = "Resource ID of the Cosmos DB account."
  value       = azurerm_cosmosdb_account.main.id
}

output "cosmos_db_endpoint" {
  description = "Cosmos DB account endpoint URL."
  value       = azurerm_cosmosdb_account.main.endpoint
}

output "sql_server_id" {
  description = "Resource ID of the Azure SQL Server."
  value       = azurerm_mssql_server.main.id
}

output "sql_server_fqdn" {
  description = "Fully qualified domain name of the Azure SQL Server."
  value       = azurerm_mssql_server.main.fully_qualified_domain_name
}

output "sql_database_id" {
  description = "Resource ID of the Azure SQL Database."
  value       = azurerm_mssql_database.main.id
}

output "storage_account_id" {
  description = "Resource ID of the application blob storage account."
  value       = azurerm_storage_account.app.id
}

output "storage_account_name" {
  description = "Name of the application blob storage account."
  value       = azurerm_storage_account.app.name
}
