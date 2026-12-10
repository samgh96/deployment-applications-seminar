output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "aks_cluster_name" {
  value = azurerm_kubernetes_cluster.main.name
}

output "acr_name" {
  value = azurerm_container_registry.main.name
}

output "acr_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "dns_label" {
  description = "DNS label for the app's public load balancer."
  value       = local.dns_label
}

output "app_fqdn" {
  description = "Public hostname of the app once the Kubernetes service is created."
  value       = "${local.dns_label}.${local.location}.cloudapp.azure.com"
}

output "get_credentials_command" {
  value = "az aks get-credentials -g ${azurerm_resource_group.main.name} -n ${azurerm_kubernetes_cluster.main.name}"
}

output "redis_hostname" {
  value = azurerm_managed_redis.main.hostname
}

output "redis_url" {
  description = "REDIS_URL for the app (TLS). The password is passed separately as REDIS_PASSWORD."
  value       = "rediss://${azurerm_managed_redis.main.hostname}:${azurerm_managed_redis.main.default_database[0].port}"
}

output "redis_password" {
  description = "Primary access key of the Azure Managed Redis database."
  value       = azurerm_managed_redis.main.default_database[0].primary_access_key
  sensitive   = true
}
