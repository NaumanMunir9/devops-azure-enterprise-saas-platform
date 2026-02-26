# ─────────────────────────────────────────────────────────────────────────────
# App Service Plan — Premium v3 (required for VNet integration + staging slots)
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_service_plan" "main" {
  name                = "asp-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = var.app_service_sku

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# User-Assigned Managed Identity
# Shared by all App Services + Functions — grants Key Vault access
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.name_prefix}-app"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

# Grant the managed identity access to read Key Vault secrets
resource "azurerm_role_assignment" "app_kv_secrets" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Web App (.NET / Angular frontend)
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_linux_web_app" "web" {
  name                = "app-${var.name_prefix}-web"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.main.id

  # Key Vault references in app settings require identity block
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    always_on = var.environment == "prod" ? true : false

    application_stack {
      dotnet_version = "8.0"
    }

    # Health check endpoint — App Service removes unhealthy instances from LB
    health_check_path = "/health"
  }

  app_settings = {
    # Application Insights — connection string preferred over instrumentation key
    APPLICATIONINSIGHTS_CONNECTION_STRING = var.application_insights_connection
    ApplicationInsightsAgent_EXTENSION_VERSION = "~3"

    # Key Vault secret references — resolved at runtime via managed identity
    # Format: @Microsoft.KeyVault(SecretUri=https://<vault>.vault.azure.net/secrets/<name>/)
    COSMOS_CONNECTION_STRING  = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/cosmos-connection-string/)"
    SQL_CONNECTION_STRING     = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/sql-connection-string/)"
    SERVICE_BUS_CONNECTION    = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/servicebus-connection-string/)"
    STORAGE_CONNECTION_STRING = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/storage-connection-string/)"

    ENVIRONMENT = var.environment
    WEBSITE_RUN_FROM_PACKAGE = "1"
  }

  # Enforce HTTPS
  https_only = true

  tags = var.tags

  lifecycle {
    # Prevent Terraform from reverting app code deployments (deployed by pipeline)
    ignore_changes = [site_config[0].application_stack]
  }
}

# Staging slot for Web App — zero-downtime deploys
resource "azurerm_linux_web_app_slot" "web_staging" {
  name           = "staging"
  app_service_id = azurerm_linux_web_app.web.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    always_on = false
    application_stack {
      dotnet_version = "8.0"
    }
    health_check_path = "/health"
  }

  # Staging slot inherits app settings from production (no separate KV references needed)
  app_settings = azurerm_linux_web_app.web.app_settings

  https_only = true
  tags       = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Core API App (.NET Core — REST API / microservice backend)
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_linux_web_app" "api" {
  name                = "app-${var.name_prefix}-api"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.main.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    always_on = var.environment == "prod" ? true : false

    application_stack {
      dotnet_version = "8.0"
    }

    health_check_path = "/health"

    # CORS — restrict to web app hostname in prod
    cors {
      allowed_origins     = var.environment == "prod" ? ["https://app-${var.name_prefix}-web.azurewebsites.net"] : ["*"]
      support_credentials = var.environment == "prod" ? true : false
    }
  }

  app_settings = {
    APPLICATIONINSIGHTS_CONNECTION_STRING      = var.application_insights_connection
    ApplicationInsightsAgent_EXTENSION_VERSION = "~3"

    COSMOS_CONNECTION_STRING  = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/cosmos-connection-string/)"
    SQL_CONNECTION_STRING     = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/sql-connection-string/)"
    SERVICE_BUS_CONNECTION    = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/servicebus-connection-string/)"
    STORAGE_CONNECTION_STRING = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/storage-connection-string/)"

    ENVIRONMENT              = var.environment
    WEBSITE_RUN_FROM_PACKAGE = "1"
  }

  https_only = true
  tags       = var.tags

  lifecycle {
    ignore_changes = [site_config[0].application_stack]
  }
}

# Staging slot for Core API
resource "azurerm_linux_web_app_slot" "api_staging" {
  name           = "staging"
  app_service_id = azurerm_linux_web_app.api.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    always_on = false
    application_stack {
      dotnet_version = "8.0"
    }
    health_check_path = "/health"
  }

  app_settings = azurerm_linux_web_app.api.app_settings
  https_only   = true
  tags         = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Function App (event-driven processing — Service Bus + timer triggers)
# ─────────────────────────────────────────────────────────────────────────────

# Storage account for Function App host — separate from app data storage
resource "azurerm_storage_account" "functions" {
  name                     = "st${replace(var.name_prefix, "-", "")}fn"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = var.tags
}

resource "azurerm_linux_function_app" "main" {
  name                = "func-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.main.id

  storage_account_name       = azurerm_storage_account.functions.name
  storage_account_access_key = azurerm_storage_account.functions.primary_access_key

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    always_on = var.environment == "prod" ? true : false

    application_stack {
      dotnet_version              = "8.0"
      use_dotnet_isolated_runtime = true
    }
  }

  app_settings = {
    APPLICATIONINSIGHTS_CONNECTION_STRING      = var.application_insights_connection
    ApplicationInsightsAgent_EXTENSION_VERSION = "~4"
    FUNCTIONS_EXTENSION_VERSION                = "~4"

    COSMOS_CONNECTION_STRING  = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/cosmos-connection-string/)"
    SQL_CONNECTION_STRING     = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/sql-connection-string/)"
    SERVICE_BUS_CONNECTION    = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/servicebus-connection-string/)"
    STORAGE_CONNECTION_STRING = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/storage-connection-string/)"

    ENVIRONMENT = var.environment
  }

  https_only = true
  tags       = var.tags

  lifecycle {
    ignore_changes = [
      app_settings["WEBSITE_RUN_FROM_PACKAGE"],
    ]
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# Diagnostic settings — forward App Service logs to Log Analytics
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "web_app" {
  count                      = var.enable_diagnostic_settings ? 1 : 0
  name                       = "diag-${azurerm_linux_web_app.web.name}"
  target_resource_id         = azurerm_linux_web_app.web.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AppServiceHTTPLogs"
  }
  enabled_log {
    category = "AppServiceConsoleLogs"
  }
  enabled_log {
    category = "AppServiceAppLogs"
  }
  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

resource "azurerm_monitor_diagnostic_setting" "api_app" {
  count                      = var.enable_diagnostic_settings ? 1 : 0
  name                       = "diag-${azurerm_linux_web_app.api.name}"
  target_resource_id         = azurerm_linux_web_app.api.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AppServiceHTTPLogs"
  }
  enabled_log {
    category = "AppServiceConsoleLogs"
  }
  enabled_log {
    category = "AppServiceAppLogs"
  }
  metric {
    category = "AllMetrics"
    enabled  = true
  }
}
