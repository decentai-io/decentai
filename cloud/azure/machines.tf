# ── Identities: a main machine writes the stores, and a worker reads its own ────────────────────────────────────────

resource "azurerm_user_assigned_identity" "machine" {
  for_each            = local.machines
  name                = "${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
}

# ── The machines: two scale sets, each of which replaces a machine that is deleted ─────────────────────────────────

locals {
  machines = {
    main   = { count = var.main_machines, type = var.main_machine_type, script = "main.sh" }
    worker = { count = var.worker_machines, type = var.worker_machine_type, script = "worker.sh" }
  }
}

resource "azurerm_linux_virtual_machine_scale_set" "machine" {
  for_each             = local.machines
  name                 = "${var.name}-${each.key}"
  computer_name_prefix = "${var.name}-${each.key}"
  resource_group_name  = azurerm_resource_group.this.name
  location             = var.location
  sku                  = each.value.type
  instances            = each.value.count
  zones                = var.zones
  overprovision        = false
  upgrade_mode         = "Manual" # a change here is for machines made later: the running ones stay as they are
  custom_data          = base64encode(local.filled[each.value.script])
  admin_username       = "azureuser"
  admin_ssh_key {
    username   = "azureuser"
    public_key = var.ssh_public_key
  }
  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = can(regex("^Standard_[A-Z]+[0-9]+p", each.value.type)) ? "server-arm64" : "server"
    version   = "latest"
  }
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 30
  }
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.machine[each.key].id]
  }
  network_interface {
    name                      = "machine"
    primary                   = true
    network_security_group_id = azurerm_network_security_group.machine[each.key].id
    ip_configuration {
      name                                   = "machine"
      primary                                = true
      subnet_id                              = azurerm_subnet.machines.id
      load_balancer_backend_address_pool_ids = each.key == "main" ? [for pool in azurerm_lb_backend_address_pool.main : pool.id] : []
      public_ip_address {
        name = "machine" # its way out, for what it fetches, and where SSH reaches it
      }
    }
  }
  depends_on = [
    azurerm_lb_rule.main, azurerm_key_vault.store, azapi_resource.made, azurerm_private_endpoint.database,
    azurerm_private_dns_zone_virtual_network_link.databases
  ]
}
