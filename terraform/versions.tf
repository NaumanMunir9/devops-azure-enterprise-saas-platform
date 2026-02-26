terraform {
  required_version = ">= 1.7.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.95"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.47"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state backend — Azure Storage Account
  # Ensure this storage account and container exist before terraform init
  backend "azurerm" {
    resource_group_name  = "rg-tfstate-saas"
    storage_account_name = "" # set via -backend-config at init time
    container_name       = "tfstate"
    key                  = "" # set via -backend-config: e.g. "prod.terraform.tfstate"
    use_azuread_auth     = true
  }
}

provider "azurerm" {
  features {
    resource_group {
      # Prevent accidental deletion of non-empty resource groups
      prevent_deletion_if_contains_resources = true
    }
    key_vault {
      # Keep soft-deleted Key Vaults recoverable for 90 days
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    app_configuration {
      purge_soft_delete_on_destroy = false
    }
  }
}

provider "azuread" {}

provider "random" {}
