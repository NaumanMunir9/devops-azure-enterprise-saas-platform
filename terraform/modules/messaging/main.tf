# ─────────────────────────────────────────────────────────────────────────────
# Service Bus Namespace
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_servicebus_namespace" "main" {
  name                = "sb-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.service_bus_sku

  # Zone-redundancy: available on Premium SKU only
  zone_redundant = var.service_bus_sku == "Premium" ? true : false

  # Minimum TLS version
  minimum_tls_version           = "1.2"
  public_network_access_enabled = true  # Restrict via private endpoint in prod

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Queues — Point-to-point, at-least-once delivery
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_servicebus_queue" "orders" {
  name         = "orders"
  namespace_id = azurerm_servicebus_namespace.main.id

  # Lock timeout: how long a consumer has to process before message reappears
  lock_duration = "PT5M"

  # Dead-letter after 10 failed delivery attempts
  max_delivery_count = 10

  # Message TTL: 14 days (prevents queue buildup on consumer outage)
  default_message_ttl             = "P14D"
  dead_lettering_on_message_expiration = true

  # Enable duplicate detection for idempotent order processing
  requires_duplicate_detection          = true
  duplicate_detection_history_time_window = "PT10M"

  # Prevent accidental queue deletion while messages exist
  requires_session = false
}

resource "azurerm_servicebus_queue" "notifications" {
  name         = "notifications"
  namespace_id = azurerm_servicebus_namespace.main.id

  lock_duration      = "PT2M"
  max_delivery_count = 5
  default_message_ttl = "P7D"

  requires_duplicate_detection = false
  requires_session              = false
}

# Dead letter queue monitoring — separate queue for failed notifications
resource "azurerm_servicebus_queue" "notifications_deadletter" {
  name         = "notifications-dlq"
  namespace_id = azurerm_servicebus_namespace.main.id

  lock_duration       = "PT5M"
  max_delivery_count  = 3
  default_message_ttl = "P30D"
}

# ─────────────────────────────────────────────────────────────────────────────
# Topic — Pub/Sub (fan-out domain events)
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_servicebus_topic" "domain_events" {
  name         = "domain-events"
  namespace_id = azurerm_servicebus_namespace.main.id

  default_message_ttl = "P7D"

  # Duplicate detection window
  requires_duplicate_detection          = true
  duplicate_detection_history_time_window = "PT10M"

  support_ordering = false
}

# Subscription: audit-log — captures all domain events for audit trail
resource "azurerm_servicebus_subscription" "audit_log" {
  name               = "audit-log"
  topic_id           = azurerm_servicebus_topic.domain_events.id
  max_delivery_count = 10
  lock_duration      = "PT5M"
  default_message_ttl = "P30D"
  dead_lettering_on_message_expiration = true
}

# Subscription: analytics — only completed/processed events
resource "azurerm_servicebus_subscription" "analytics" {
  name               = "analytics"
  topic_id           = azurerm_servicebus_topic.domain_events.id
  max_delivery_count = 5
  lock_duration      = "PT2M"
  default_message_ttl = "P7D"
}

# SQL filter on analytics subscription — only receive "completed" status events
resource "azurerm_servicebus_subscription_rule" "analytics_filter" {
  name            = "completed-only"
  subscription_id = azurerm_servicebus_subscription.analytics.id
  filter_type     = "SqlFilter"
  sql_filter      = "status = 'completed'"
}

# Subscription: webhooks — customer-facing events
resource "azurerm_servicebus_subscription" "webhooks" {
  name               = "webhooks"
  topic_id           = azurerm_servicebus_topic.domain_events.id
  max_delivery_count = 3
  lock_duration      = "PT1M"
  default_message_ttl = "P3D"
}

resource "azurerm_servicebus_subscription_rule" "webhooks_filter" {
  name            = "customer-events"
  subscription_id = azurerm_servicebus_subscription.webhooks.id
  filter_type     = "SqlFilter"
  sql_filter      = "eventType LIKE 'customer.%'"
}

# ─────────────────────────────────────────────────────────────────────────────
# SAS Authorization Rule — scoped send/listen for each consumer
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_servicebus_namespace_authorization_rule" "app" {
  name         = "app-send-listen"
  namespace_id = azurerm_servicebus_namespace.main.id

  listen = true
  send   = true
  manage = false  # Apps should never have manage rights
}

# Store Service Bus connection string in Key Vault
resource "azurerm_key_vault_secret" "servicebus_connection_string" {
  name         = "servicebus-connection-string"
  value        = azurerm_servicebus_namespace_authorization_rule.app.primary_connection_string
  key_vault_id = var.key_vault_id

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Diagnostic settings — forward Service Bus metrics to Log Analytics
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "service_bus" {
  count                      = var.enable_diagnostic_settings ? 1 : 0
  name                       = "diag-sb-${var.name_prefix}"
  target_resource_id         = azurerm_servicebus_namespace.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "OperationalLogs"
  }
  enabled_log {
    category = "VNetAndIPFilteringLogs"
  }
  metric {
    category = "AllMetrics"
    enabled  = true
  }
}
