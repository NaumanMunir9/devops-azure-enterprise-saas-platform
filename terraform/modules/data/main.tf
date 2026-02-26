data "azurerm_client_config" "current" {}

# ─────────────────────────────────────────────────────────────────────────────
# Key Vault — all secrets, connection strings, certificates
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_key_vault" "main" {
  name                = "kv-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = var.key_vault_sku

  # Soft delete protects against accidental deletion (90-day recovery window)
  soft_delete_retention_days  = 90
  purge_protection_enabled    = var.environment == "prod" ? true : false
  enable_rbac_authorization   = true  # Use RBAC, not access policies

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
    # Allow pipeline agent IPs and VNet — add via var in production
    ip_rules       = []
  }

  tags = var.tags
}

# Allow the Terraform service principal to manage secrets during provisioning
resource "azurerm_role_assignment" "tf_kv_admin" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = data.azurerm_client_config.current.object_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Cosmos DB — multi-tenant NoSQL (SQL API)
# Partition key: /tenantId — all collections follow this pattern
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_cosmosdb_account" "main" {
  name                = "cosmos-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  offer_type          = "Standard"
  kind                = "GlobalDocumentDB"

  consistency_policy {
    consistency_level       = var.cosmos_consistency_level
    max_interval_in_seconds = var.cosmos_consistency_level == "BoundedStaleness" ? 300 : null
    max_staleness_prefix    = var.cosmos_consistency_level == "BoundedStaleness" ? 100000 : null
  }

  # Primary region is always the deployment region
  geo_location {
    location          = var.location
    failover_priority = 0
  }

  # Optional geo-replication for production multi-region scenarios
  dynamic "geo_location" {
    for_each = var.enable_multi_region ? [1] : []
    content {
      location          = var.secondary_location
      failover_priority = 1
    }
  }

  # Disable public access — use private endpoints in production
  public_network_access_enabled = var.environment != "prod"

  # Enable analytical store for Power BI / Synapse integration
  analytical_storage_enabled = false

  tags = var.tags
}

# Cosmos Database
resource "azurerm_cosmosdb_sql_database" "main" {
  name                = "saas-db"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
}

# Core containers — partition key is /tenantId for multi-tenant isolation
resource "azurerm_cosmosdb_sql_container" "tenants" {
  name                = "tenants"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
  database_name       = azurerm_cosmosdb_sql_database.main.name
  partition_key_path  = "/tenantId"
  throughput          = 400
}

resource "azurerm_cosmosdb_sql_container" "events" {
  name                = "domain-events"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.main.name
  database_name       = azurerm_cosmosdb_sql_database.main.name
  partition_key_path  = "/tenantId"
  throughput          = 400

  # TTL: events expire after 90 days (configurable)
  default_ttl = 60 * 60 * 24 * 90
}

# Store Cosmos primary connection string in Key Vault
resource "azurerm_key_vault_secret" "cosmos_connection" {
  name         = "cosmos-connection-string"
  value        = azurerm_cosmosdb_account.main.primary_sql_connection_string
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [azurerm_role_assignment.tf_kv_admin]

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Azure SQL Server + Database
# ─────────────────────────────────────────────────────────────────────────────
resource "random_password" "sql_admin" {
  length      = 24
  special     = true
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
  min_special = 2
}

resource "azurerm_mssql_server" "main" {
  name                         = "sql-${var.name_prefix}"
  resource_group_name          = var.resource_group_name
  location                     = var.location
  version                      = "12.0"
  administrator_login          = "sqladmin"
  administrator_login_password = random_password.sql_admin.result

  # Azure AD admin — prefer AAD auth over SQL auth in production
  azuread_administrator {
    login_username = "TerraformServicePrincipal"
    object_id      = data.azurerm_client_config.current.object_id
  }

  minimum_tls_version  = "1.2"
  public_network_access_enabled = var.environment != "prod"

  tags = var.tags
}

resource "azurerm_mssql_database" "main" {
  name         = "db-${var.name_prefix}"
  server_id    = azurerm_mssql_server.main.id
  collation    = "SQL_Latin1_General_CP1_CI_AS"
  license_type = "LicenseIncluded"
  sku_name     = var.sql_sku

  # Point-in-time restore retention
  geo_backup_enabled                    = var.environment == "prod"
  storage_account_type                  = var.environment == "prod" ? "Geo" : "Local"

  tags = var.tags
}

# Store SQL admin password in Key Vault
resource "azurerm_key_vault_secret" "sql_admin_password" {
  name         = "sql-admin-password"
  value        = random_password.sql_admin.result
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [azurerm_role_assignment.tf_kv_admin]
}

# Store SQL connection string in Key Vault
resource "azurerm_key_vault_secret" "sql_connection_string" {
  name         = "sql-connection-string"
  value        = "Server=tcp:${azurerm_mssql_server.main.fully_qualified_domain_name},1433;Database=${azurerm_mssql_database.main.name};Authentication=Active Directory Managed Identity;"
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [azurerm_role_assignment.tf_kv_admin]
}

# ─────────────────────────────────────────────────────────────────────────────
# Blob Storage Account — documents, media uploads, exports
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_storage_account" "app" {
  name                     = "st${replace(var.name_prefix, "-", "")}app"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = var.environment == "prod" ? "GRS" : "LRS"
  min_tls_version          = "TLS1_2"

  blob_properties {
    # Soft delete for blobs — 30-day recovery in prod
    delete_retention_policy {
      days = var.environment == "prod" ? 30 : 7
    }
    container_delete_retention_policy {
      days = var.environment == "prod" ? 30 : 7
    }
  }

  tags = var.tags
}

resource "azurerm_storage_container" "uploads" {
  name                  = "uploads"
  storage_account_name  = azurerm_storage_account.app.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "exports" {
  name                  = "exports"
  storage_account_name  = azurerm_storage_account.app.name
  container_access_type = "private"
}

# Store storage connection string in Key Vault
resource "azurerm_key_vault_secret" "storage_connection_string" {
  name         = "storage-connection-string"
  value        = azurerm_storage_account.app.primary_connection_string
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [azurerm_role_assignment.tf_kv_admin]
}

# ─────────────────────────────────────────────────────────────────────────────
# Diagnostic settings
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "cosmos" {
  count                      = var.enable_diagnostic_settings ? 1 : 0
  name                       = "diag-cosmos-${var.name_prefix}"
  target_resource_id         = azurerm_cosmosdb_account.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DataPlaneRequests"
  }
  enabled_log {
    category = "QueryRuntimeStatistics"
  }
  metric {
    category = "Requests"
    enabled  = true
  }
}

resource "azurerm_monitor_diagnostic_setting" "sql" {
  count                      = var.enable_diagnostic_settings ? 1 : 0
  name                       = "diag-sql-${var.name_prefix}"
  target_resource_id         = azurerm_mssql_database.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }
  enabled_log {
    category = "Errors"
  }
  enabled_log {
    category = "Timeouts"
  }
  metric {
    category = "Basic"
    enabled  = true
  }
}
