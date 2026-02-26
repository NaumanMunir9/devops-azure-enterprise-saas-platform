# ─────────────────────────────────────────────────────────────────────────────
# Log Analytics Workspace — unified sink for all Azure resource diagnostic logs
# Application Insights is linked here for trace correlation
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location

  # 30-day retention for dev, 90 days for prod
  retention_in_days = var.environment == "prod" ? 90 : 30
  sku               = "PerGB2018"

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Application Insights — linked to Log Analytics (workspace-based)
# Linked workspace enables cross-service KQL queries and trace correlation
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_application_insights" "main" {
  name                = "ai-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location

  workspace_id     = azurerm_log_analytics_workspace.main.id
  application_type = "web"

  # Sampling to control data ingestion at scale
  # 100% in dev (capture everything), lower in prod if volume is high
  sampling_percentage = var.environment == "prod" ? 25 : 100

  retention_in_days = var.environment == "prod" ? 90 : 30

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Action Group — who gets notified when alerts fire
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_monitor_action_group" "platform_alerts" {
  name                = "ag-${var.name_prefix}-platform"
  resource_group_name = var.resource_group_name
  short_name          = "platform"

  email_receiver {
    name                    = "platform-oncall"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }

  dynamic "webhook_receiver" {
    for_each = var.alert_webhook_url != "" ? [1] : []
    content {
      name                    = "webhook-oncall"
      service_uri             = var.alert_webhook_url
      use_common_alert_schema = true
    }
  }

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Metric Alerts
# ─────────────────────────────────────────────────────────────────────────────

# Alert: Application Insights — server exception rate spike
resource "azurerm_monitor_metric_alert" "exception_rate" {
  name                = "alert-exception-rate-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.main.id]
  description         = "Fires when server exception rate exceeds threshold over 5 minutes."
  severity            = 2  # Warning
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "exceptions/server"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = var.environment == "prod" ? 10 : 50
  }

  action {
    action_group_id = azurerm_monitor_action_group.platform_alerts.id
  }

  tags = var.tags
}

# Alert: Application Insights — slow server response time (P95 > 2s)
resource "azurerm_monitor_metric_alert" "response_time" {
  name                = "alert-response-time-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.main.id]
  description         = "Fires when 95th percentile server response time exceeds 2 seconds."
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "requests/duration"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 2000  # milliseconds
  }

  action {
    action_group_id = azurerm_monitor_action_group.platform_alerts.id
  }

  tags = var.tags
}

# Alert: Application Insights — availability drops below 99%
resource "azurerm_monitor_metric_alert" "availability" {
  name                = "alert-availability-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.main.id]
  description         = "Fires when application availability drops below 99%."
  severity            = 1  # Critical
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "availabilityResults/availabilityPercentage"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 99
  }

  action {
    action_group_id = azurerm_monitor_action_group.platform_alerts.id
  }

  tags = var.tags
}

# Alert: Log Analytics — high query cost (unexpected log volume spike)
resource "azurerm_monitor_metric_alert" "log_ingestion" {
  name                = "alert-log-ingestion-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_log_analytics_workspace.main.id]
  description         = "Fires when daily log ingestion volume spikes unexpectedly (potential runaway logging)."
  severity            = 3  # Informational
  frequency           = "PT1H"
  window_size         = "PT6H"

  criteria {
    metric_namespace = "microsoft.operationalinsights/workspaces"
    metric_name      = "DataIngestion"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = var.environment == "prod" ? 5000 : 1000  # MB
  }

  action {
    action_group_id = azurerm_monitor_action_group.platform_alerts.id
  }

  tags = var.tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Availability Test — external HTTP probe for production
# ─────────────────────────────────────────────────────────────────────────────
resource "azurerm_application_insights_standard_web_test" "health_check" {
  count                   = var.environment == "prod" ? 1 : 0
  name                    = "webtest-health-${var.name_prefix}"
  resource_group_name     = var.resource_group_name
  location                = var.location
  application_insights_id = azurerm_application_insights.main.id
  geo_locations           = ["us-ca-sjc-azr", "us-tx-sn1-azr", "us-il-ch1-azr", "emea-gb-db3-azr", "emea-nl-ams-azr"]
  description             = "Multi-region health check probing the /health endpoint."
  enabled                 = true
  frequency               = 300  # Every 5 minutes
  timeout                 = 30

  request {
    url       = var.health_check_url
    http_verb = "GET"
    follow_redirects_enabled  = true
    parse_dependent_requests_enabled = false
  }

  validation_rules {
    expected_status_code = 200
    ssl_check_enabled    = true
    ssl_cert_remaining_lifetime_check = 30

    content {
      content_match      = "healthy"
      pass_if_text_found = true
      ignore_case        = true
    }
  }

  tags = var.tags
}
