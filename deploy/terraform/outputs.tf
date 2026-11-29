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

output "secret_key_base" {
  value     = random_password.secret_key_base.result
  sensitive = true
}

output "release_cookie" {
  value     = random_password.release_cookie.result
  sensitive = true
}

output "redis_password" {
  value     = random_password.redis.result
  sensitive = true
}
