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
  value = azurerm_redis_cache.main.hostname
}

output "redis_url" {
  description = "REDIS_URL for the app (TLS, database 0). The password is passed separately as REDIS_PASSWORD."
  value       = "rediss://${azurerm_redis_cache.main.hostname}:${azurerm_redis_cache.main.ssl_port}/0"
}

output "redis_password" {
  description = "Primary access key of the Azure Cache for Redis instance."
  value       = azurerm_redis_cache.main.primary_access_key
  sensitive   = true
}

output "egress_ip" {
  description = "Fixed outbound IP of the cluster; the only client IP the Redis firewall admits by default."
  value       = azurerm_public_ip.egress.ip_address
}
