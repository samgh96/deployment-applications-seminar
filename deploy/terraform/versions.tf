terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Keep state remotely for anything beyond a personal experiment, e.g.:
  #
  # backend "azurerm" {
  #   resource_group_name  = "rg-tfstate"
  #   storage_account_name = "sttfstate<unique>"
  #   container_name       = "tfstate"
  #   key                  = "leaderboard.tfstate"
  # }
}

provider "azurerm" {
  features {}

  # azurerm 4.x needs a subscription: set it here or export ARM_SUBSCRIPTION_ID.
  subscription_id = var.subscription_id
}
