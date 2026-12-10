locals {
  name     = "${var.prefix}-${var.environment}"
  suffix   = random_string.suffix.result
  location = lower(replace(var.location, " ", ""))

  # Public DNS label for the app's load balancer:
  #   <dns_label>.<location>.cloudapp.azure.com
  dns_label = "${local.name}-${local.suffix}"

  tags = merge({
    project     = var.prefix
    environment = var.environment
    managed_by  = "terraform"
  }, var.tags)
}

# Globally unique names (ACR, DNS label) need a random suffix.
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
  numeric = true
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name}"
  location = local.location
  tags     = local.tags
}

# ---------------------------------------------------------------- Network

resource "azurerm_virtual_network" "main" {
  name                = "vnet-${local.name}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = [var.vnet_address_space]
  tags                = local.tags
}

resource "azurerm_subnet" "aks" {
  name                 = "snet-aks"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [var.aks_subnet_prefix]
}

# ---------------------------------------------------------------- Registry

resource "azurerm_container_registry" "main" {
  name                = "acr${replace(var.prefix, "-", "")}${var.environment}${local.suffix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  # Basic: the cheapest tier (10 GB of storage), plenty for one image.
  sku           = "Basic"
  admin_enabled = false
  tags          = local.tags
}

# ---------------------------------------------------------------- AKS

# A user-assigned control-plane identity can be granted rights on the VNet
# *before* the cluster exists, so load balancers work on first deploy.
resource "azurerm_user_assigned_identity" "aks" {
  name                = "id-aks-${local.name}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_role_assignment" "aks_network" {
  scope                = azurerm_virtual_network.main.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

resource "azurerm_kubernetes_cluster" "main" {
  name                = "aks-${local.name}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  dns_prefix          = local.name
  kubernetes_version  = var.kubernetes_version
  sku_tier            = var.aks_sku_tier

  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  # Not used by the app yet; enables Entra workload identity for later
  # (e.g. Key Vault via the secrets store CSI driver).
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  # One small burstable node, no autoscaler. The app's replicas share it.
  default_node_pool {
    name                        = "system"
    vm_size                     = var.node_vm_size
    node_count                  = var.node_count
    vnet_subnet_id              = azurerm_subnet.aks.id
    zones                       = length(var.availability_zones) > 0 ? var.availability_zones : null
    temporary_name_for_rotation = "tmpsystem"

    # The default is a 128 GB Premium SSD; 30 GB is enough for the node.
    os_disk_size_gb = var.node_os_disk_size_gb

    upgrade_settings {
      # Upgrades briefly add one extra node, then remove it.
      max_surge = "1"
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium" # enforces k8s/base/network-policies.yaml
    load_balancer_sku   = "standard"
    pod_cidr            = "192.168.0.0/16"
    service_cidr        = "10.0.0.0/16"
    dns_service_ip      = "10.0.0.10"
  }

  # No Container Insights / Log Analytics: log ingestion is billed per GB.
  # `kubectl logs` still works.

  tags = local.tags

  depends_on = [azurerm_role_assignment.aks_network]
}

# Let the nodes pull images from the registry without credentials.
resource "azurerm_role_assignment" "acr_pull" {
  scope                            = azurerm_container_registry.main.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

# ---------------------------------------------------------------- Redis
#
# Azure Managed Redis holds the leaderboards (sorted sets) and carries the
# Pub/Sub messages that fan score updates out to every app replica. (Azure
# Cache for Redis is retiring and no longer accepts new caches.)
#
# Balanced_B0 without high availability by default: the smallest, cheapest
# size (single node, no SLA, no persistence). It uses its public endpoint,
# TLS only, and the access key. Managed Redis has no IP firewall, so the key
# is the only protection; a private endpoint would keep it off the internet
# but costs extra.

resource "azurerm_managed_redis" "main" {
  name                = "redis-${local.name}-${local.suffix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  sku_name                  = var.redis_sku_name
  high_availability_enabled = var.redis_high_availability
  public_network_access     = "Enabled"

  default_database {
    # Entra ID auth is the default; the app authenticates with the key.
    access_keys_authentication_enabled = true
    client_protocol                    = "Encrypted"
    # One endpoint that behaves like a single Redis (no cluster client
    # needed); MULTI/EXEC works because each one touches a single key.
    clustering_policy = "EnterpriseCluster"
    # Leaderboards are the source of truth, not a cache: never evict keys.
    # When memory runs out writes fail (the API returns 503) instead.
    eviction_policy = "NoEviction"
  }

  tags = local.tags
}
