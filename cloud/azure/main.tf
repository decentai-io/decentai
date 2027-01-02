# DecentAI on Azure, for many people: main machines behind a load balancer, workers that run the sessions and the
# agents' programs, and everything that is kept in Azure's own managed databases and storage. Nothing that matters is
# on a machine: one that is lost is replaced by another. Once it is made, one command on a main machine makes the
# deployment: the outputs say which.

terraform {
  required_version = ">= 1.3"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0, < 6.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = ">= 2.0, < 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0, < 4.0"
    }
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id
  # What a new subscription may not have been used for yet.
  resource_providers_to_register = [
    "Microsoft.Compute", "Microsoft.DocumentDB", "Microsoft.KeyVault", "Microsoft.ManagedIdentity", "Microsoft.Network",
    "Microsoft.Storage"
  ]
  features {}
}

provider "azapi" {
  subscription_id = var.subscription_id
}

data "azurerm_client_config" "this" {}

resource "azurerm_resource_group" "this" {
  name     = var.name
  location = var.location
}

# A vault's, a database's and a storage account's names are the world's, so each has this at its end.
resource "random_id" "own" {
  byte_length = 4
}

locals {
  # The main machines' stores, one for each kind of node that they run and one that is filled here, and the workers'.
  store   = "azure:${local.vaults["main"]}/store"
  workers = "azure:${local.vaults["workers"]}"
  filled = {
    for script in ["main.sh", "worker.sh"] : script => replace(replace(replace(replace(replace(replace(replace(
      file("${path.module}/../machines/${script}"), "@VERSION@", var.decentai_version), "@DOMAIN@", var.domain),
      "@EMAIL@", var.email), "@STORE@", local.store), "@WORKERS@", local.workers),
    "@KINDS@", join(" ", var.worker_kinds)), "@CONTROLLERS@", "${azurerm_lb.inner.private_ip_address}:8004")
  }
}
