# ── The databases: Azure DocumentDB, which speaks MongoDB's language ────────────────────────────────────────────────
#    The controllers have one of their own: it holds the deployment's signing key. The monitors and the api nodes share
#    the other. Each is reached inside the network alone.

resource "random_password" "database" {
  for_each = local.databases
  length   = 40
  special  = false
}

locals {
  databases = toset(["controllers", "others"])
  # Where each kind's documents are: its own database on one of the two.
  addresses = {
    for kind, cluster in { controller = "controllers", monitor = "others", api = "others" } : kind => join("", [
      "mongodb+srv://decentai:${random_password.database[cluster].result}",
      "@${azurerm_mongo_cluster.this[cluster].name}.global.mongocluster.cosmos.azure.com/${kind}",
    "?tls=true&authMechanism=SCRAM-SHA-256&retryWrites=false&maxIdleTimeMS=120000"])
  }
}

resource "azurerm_mongo_cluster" "this" {
  for_each               = local.databases
  name                   = "${var.name}-${each.key}-${random_id.own.hex}"
  resource_group_name    = azurerm_resource_group.this.name
  location               = var.location
  administrator_username = "decentai"
  administrator_password = random_password.database[each.key].result
  version                = "8.0"
  compute_tier           = var.database_tier
  storage_size_in_gb     = var.database_disk
  shard_count            = 1
  high_availability_mode = var.database_standby ? "ZoneRedundantPreferred" : "Disabled"
  public_network_access  = "Disabled"
}

resource "azurerm_private_dns_zone" "databases" {
  name                = "privatelink.mongocluster.cosmos.azure.com"
  resource_group_name = azurerm_resource_group.this.name
}

resource "azurerm_private_dns_zone_virtual_network_link" "databases" {
  name                = var.name
  private_dns_zone_id = azurerm_private_dns_zone.databases.id
  virtual_network_id  = azurerm_virtual_network.this.id
}

resource "azurerm_private_endpoint" "database" {
  for_each            = local.databases
  name                = "${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  subnet_id           = azurerm_subnet.databases.id
  private_service_connection {
    name                           = each.key
    private_connection_resource_id = azurerm_mongo_cluster.this[each.key].id
    subresource_names              = ["MongoCluster"]
    is_manual_connection           = false
  }
  private_dns_zone_group {
    name                 = "databases"
    private_dns_zone_ids = [azurerm_private_dns_zone.databases.id]
  }
}

# ── The files: a container, which the machines' subnet alone reaches ───────────────────────────────────────────────

resource "azurerm_storage_account" "files" {
  name                            = substr("${replace(var.name, "-", "")}${random_id.own.hex}", 0, 24)
  resource_group_name             = azurerm_resource_group.this.name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = var.files_replication
  allow_nested_items_to_be_public = false
  network_rules {
    default_action             = "Deny"
    bypass                     = ["None"]
    virtual_network_subnet_ids = [azurerm_subnet.machines.id]
  }
}

resource "azurerm_storage_container" "files" {
  name               = "files"
  storage_account_id = azurerm_storage_account.files.id
}

# Azure deletes nothing that has one.
resource "azurerm_management_lock" "kept" {
  for_each   = var.protect ? merge({ for name in local.databases : name => azurerm_mongo_cluster.this[name].id }, { files = azurerm_storage_account.files.id }) : {}
  name       = "decentai"
  scope      = each.value
  lock_level = "CanNotDelete"
  notes      = "What DecentAI keeps. Apply the recipe with protect = false before deleting it."
}

# ── The stores: what the nodes start from, in two vaults, which the machines' subnet alone reaches ─────────────────
#    Here is what this recipe made for them. The rest is written by the machine that the deployment is made on.

locals {
  vaults = { for each in ["main", "workers"] : each => "dai${random_id.own.hex}-${each}" }
  made = {
    controller = "CONTROLLER_DATABASE=${local.addresses["controller"]}"
    monitor    = "MONITOR_DATABASE=${local.addresses["monitor"]}"
    api = join("\n", [for name, value in merge(var.api_variables, {
      API_DATABASE                = local.addresses["api"]
      API_FILES                   = "azure://${azurerm_storage_container.files.name}"
      API_FILES_CONNECTION_STRING = azurerm_storage_account.files.primary_connection_string
    }) : "${name}=${value}"])
  }
}

resource "azurerm_key_vault" "store" {
  for_each                   = local.vaults
  name                       = each.value
  resource_group_name        = azurerm_resource_group.this.name
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.this.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = false
  soft_delete_retention_days = 7
  access_policy {
    tenant_id          = data.azurerm_client_config.this.tenant_id
    object_id          = azurerm_user_assigned_identity.machine["main"].principal_id
    secret_permissions = ["Get", "Set"]
  }
  dynamic "access_policy" {
    for_each = each.key == "workers" ? [1] : []
    content {
      tenant_id          = data.azurerm_client_config.this.tenant_id
      object_id          = azurerm_user_assigned_identity.machine["worker"].principal_id
      secret_permissions = ["Get"]
    }
  }
  network_acls {
    default_action             = "Deny"
    bypass                     = "None"
    virtual_network_subnet_ids = [azurerm_subnet.machines.id]
  }
}

# Written through Azure's management, not the vault's own address, which is closed to everyone but the machines.
resource "azapi_resource" "made" {
  for_each  = toset(["controller", "monitor", "api"])
  type      = "Microsoft.KeyVault/vaults/secrets@2023-07-01"
  name      = "store-made-config-${each.key}"
  parent_id = azurerm_key_vault.store["main"].id
  body      = { properties = { value = local.made[each.key] } }
}
