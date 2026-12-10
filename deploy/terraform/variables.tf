variable "subscription_id" {
  description = "Azure subscription ID. Leave null to use ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Short name used in every resource name (lowercase letters, digits, hyphens)."
  type        = string
  default     = "leaderboard"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}$", var.prefix))
    error_message = "prefix must be 2-15 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Environment name, e.g. dev, staging, prod."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z0-9]{1,8}$", var.environment))
    error_message = "environment must be 1-8 lowercase letters or digits."
  }
}

variable "location" {
  description = "Azure region in short form, e.g. westeurope, eastus2, swedencentral."
  type        = string
  default     = "westeurope"
}

variable "kubernetes_version" {
  description = "AKS Kubernetes version (e.g. \"1.33\"). null uses the region's default."
  type        = string
  default     = null
}

variable "aks_sku_tier" {
  description = "AKS control plane tier: Free (no SLA) or Standard (uptime SLA)."
  type        = string
  default     = "Free"

  validation {
    condition     = contains(["Free", "Standard", "Premium"], var.aks_sku_tier)
    error_message = "aks_sku_tier must be Free, Standard or Premium."
  }
}

variable "node_vm_size" {
  description = "VM size for the node pool."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "node_min_count" {
  description = "Minimum nodes for the cluster autoscaler."
  type        = number
  default     = 2
}

variable "node_max_count" {
  description = "Maximum nodes for the cluster autoscaler."
  type        = number
  default     = 4
}

variable "availability_zones" {
  description = "Zones for the node pool. Use [] in regions without availability zones."
  type        = list(string)
  default     = ["1", "2", "3"]
}

variable "vnet_address_space" {
  description = "Address space of the virtual network."
  type        = string
  default     = "10.10.0.0/16"
}

variable "aks_subnet_prefix" {
  description = "Subnet for AKS nodes (pods use the overlay pod_cidr, not this subnet)."
  type        = string
  default     = "10.10.0.0/20"
}

variable "private_endpoint_subnet_prefix" {
  description = "Subnet for private endpoints (Azure Cache for Redis)."
  type        = string
  default     = "10.10.16.0/24"
}

variable "redis_sku_name" {
  description = "Azure Cache for Redis tier: Basic (single node, no SLA), Standard (primary/replica) or Premium (zones, persistence)."
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.redis_sku_name)
    error_message = "redis_sku_name must be Basic, Standard or Premium."
  }
}

variable "redis_capacity" {
  description = "Cache size within the tier: 0-6 for Basic/Standard (C0 = 250 MB, C1 = 1 GB, ...), 1-5 for Premium (P1 = 6 GB, ...)."
  type        = number
  default     = 1
}

variable "redis_public_network_access_enabled" {
  description = "Allow access over the public internet in addition to the private endpoint. Keep false outside of debugging."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Extra tags for all resources."
  type        = map(string)
  default     = {}
}
