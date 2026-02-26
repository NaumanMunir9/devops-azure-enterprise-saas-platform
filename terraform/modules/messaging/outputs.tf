output "service_bus_namespace_id" {
  description = "Resource ID of the Service Bus namespace."
  value       = azurerm_servicebus_namespace.main.id
}

output "service_bus_namespace_fqdn" {
  description = "Fully qualified domain name of the Service Bus namespace."
  value       = "${azurerm_servicebus_namespace.main.name}.servicebus.windows.net"
}

output "orders_queue_id" {
  description = "Resource ID of the orders queue."
  value       = azurerm_servicebus_queue.orders.id
}

output "notifications_queue_id" {
  description = "Resource ID of the notifications queue."
  value       = azurerm_servicebus_queue.notifications.id
}

output "domain_events_topic_id" {
  description = "Resource ID of the domain-events topic."
  value       = azurerm_servicebus_topic.domain_events.id
}
