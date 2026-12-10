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
  description = "Azure region in short form. Azure for Students subscriptions only allow a few (check with `az policy assignment list`)."
  type        = string
  default     = "spaincentral"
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
  description = "VM size for the single node. AKS needs at least 2 vCPUs and 4 GB of memory; B2als_v2 is the cheapest such size."
  type        = string
  default     = "Standard_B2als_v2"
}

variable "node_count" {
  description = "Number of nodes (no autoscaler)."
  type        = number
  default     = 1
}

variable "node_os_disk_size_gb" {
  description = "OS disk size of each node in GB (the AKS default is 128)."
  type        = number
  default     = 30
}

variable "availability_zones" {
  description = "Zones for the node pool. [] (the default) lets Azure place the node anywhere."
  type        = list(string)
  default     = []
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

variable "redis_sku_name" {
  description = "Azure Managed Redis size, e.g. Balanced_B0 (the smallest), Balanced_B1, MemoryOptimized_M10."
  type        = string
  default     = "Balanced_B0"
}

variable "redis_high_availability" {
  description = "Replicate the cache across two nodes (roughly doubles its price)."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Extra tags for all resources."
  type        = map(string)
  default     = {}
}
