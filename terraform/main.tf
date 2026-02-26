locals {
  name_prefix = "${var.resource_prefix}-${var.environment}"

  # Standard tags applied to every resource. Merge with any caller-supplied tags.
  common_tags = merge({
    environment  = var.environment
    managed_by   = "terraform"
    project      = "enterprise-saas-platform"
    provisioned  = timestamp()
  }, var.tags)
}

# ─────────────────────────────────────────────────────────────────────────────
# Resource Group
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.common_tags
}

# ─────────────────────────────────────────────────────────────────────────────
# MODULE: observability  (provisioned first — App Services reference AI key)
# ─────────────────────────────────────────────────────────────────────────────
module "observability" {
  source = "./modules/observability"

  resource_group_name        = azurerm_resource_group.main.name
  location                   = var.location
  name_prefix                = local.name_prefix
  alert_email                = var.alert_email
  alert_webhook_url          = var.alert_webhook_url
  enable_diagnostic_settings = var.enable_diagnostic_settings
  tags                       = local.common_tags
}

# ─────────────────────────────────────────────────────────────────────────────
# MODULE: data  (Cosmos DB + SQL + Storage + Key Vault)
# ─────────────────────────────────────────────────────────────────────────────
module "data" {
  source = "./modules/data"

  resource_group_name        = azurerm_resource_group.main.name
  location                   = var.location
  name_prefix                = local.name_prefix
  environment                = var.environment
  cosmos_consistency_level   = var.cosmos_consistency_level
  enable_multi_region        = var.enable_cosmos_multi_region
  secondary_location         = var.cosmos_secondary_location
  sql_sku                    = var.sql_sku
  key_vault_sku              = var.key_vault_sku
  log_analytics_workspace_id = module.observability.log_analytics_workspace_id
  enable_diagnostic_settings = var.enable_diagnostic_settings
  tags                       = local.common_tags

  depends_on = [module.observability]
}

# ─────────────────────────────────────────────────────────────────────────────
# MODULE: messaging  (Service Bus + topics + queues)
# Depends on data module to store SAS connection strings in Key Vault
# ─────────────────────────────────────────────────────────────────────────────
module "messaging" {
  source = "./modules/messaging"

  resource_group_name        = azurerm_resource_group.main.name
  location                   = var.location
  name_prefix                = local.name_prefix
  service_bus_sku            = var.service_bus_sku
  key_vault_id               = module.data.key_vault_id
  log_analytics_workspace_id = module.observability.log_analytics_workspace_id
  enable_diagnostic_settings = var.enable_diagnostic_settings
  tags                       = local.common_tags

  depends_on = [module.data]
}

# ─────────────────────────────────────────────────────────────────────────────
# MODULE: app-services  (App Service Plan + Web App + API + Functions)
# Depends on all other modules — references KV secrets, AI instrumentation key
# ─────────────────────────────────────────────────────────────────────────────
module "app_services" {
  source = "./modules/app-services"

  resource_group_name             = azurerm_resource_group.main.name
  location                        = var.location
  name_prefix                     = local.name_prefix
  environment                     = var.environment
  app_service_sku                 = var.app_service_sku
  app_service_instances           = var.app_service_instances
  key_vault_id                    = module.data.key_vault_id
  key_vault_uri                   = module.data.key_vault_uri
  application_insights_key        = module.observability.application_insights_instrumentation_key
  application_insights_connection = module.observability.application_insights_connection_string
  log_analytics_workspace_id      = module.observability.log_analytics_workspace_id
  enable_diagnostic_settings      = var.enable_diagnostic_settings
  tags                            = local.common_tags

  depends_on = [module.data, module.messaging, module.observability]
}
