# ── The network: a subnet for the machines, and one for what the databases are reached at ──────────────────────────

resource "azurerm_virtual_network" "this" {
  name                = var.name
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  address_space       = ["10.80.0.0/16"]
}

resource "azurerm_subnet" "machines" {
  name                 = "machines"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.80.0.0/20"]
  dynamic "service_endpoint" {
    for_each = ["Microsoft.KeyVault", "Microsoft.Storage"]
    content {
      service = service_endpoint.value
    }
  }
}

resource "azurerm_subnet" "databases" {
  name                 = "databases"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.80.16.0/24"]
}

# ── The firewall: people reach the edges, a shell comes from where you say, and the machines reach each other's nodes
#    (Azure's own rules AllowVnetInBound and AllowAzureLoadBalancerInBound) ─────────────────────────────────────────

locals {
  let_in = {
    main = {
      web    = { priority = 100, ports = ["80", "443"], from = "Internet" }
      shells = { priority = 110, ports = ["22"], from = var.ssh_source }
    }
    worker = {
      shells = { priority = 110, ports = ["22"], from = var.ssh_source }
    }
  }
}

resource "azurerm_network_security_group" "machine" {
  for_each            = local.let_in
  name                = "${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  dynamic "security_rule" {
    for_each = each.value
    content {
      name                       = security_rule.key
      priority                   = security_rule.value.priority
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_address_prefix      = security_rule.value.from
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_ranges    = security_rule.value.ports
    }
  }
}

# ── The load balancers: each passes connections on as they come, so that TLS ends at DecentAI's own nodes ──────────

resource "azurerm_public_ip" "web" {
  name                = "${var.name}-web"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = var.zones
  lifecycle {
    ignore_changes = [zones] # another choice of zones later is for machines alone: the address stays
  }
}

resource "azurerm_lb" "web" {
  name                = "${var.name}-web"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  sku                 = "Standard"
  frontend_ip_configuration {
    name                 = "web"
    public_ip_address_id = azurerm_public_ip.web.id
  }
}

resource "azurerm_lb" "inner" {
  name                = "${var.name}-inner"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  sku                 = "Standard"
  frontend_ip_configuration {
    name                          = "inner"
    subnet_id                     = azurerm_subnet.machines.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.80.0.4"
    zones                         = var.zones
  }
  lifecycle {
    ignore_changes = [frontend_ip_configuration[0].zones]
  }
}

locals {
  balancers = { web = azurerm_lb.web.id, inner = azurerm_lb.inner.id }
  # What is passed on: to which port of the main machines.
  passed = {
    https       = { through = "web", port = 443 }
    http        = { through = "web", port = 80 }
    controllers = { through = "inner", port = 8004 }
  }
}

resource "azurerm_lb_backend_address_pool" "main" {
  for_each        = local.balancers
  name            = "main"
  loadbalancer_id = each.value
}

resource "azurerm_lb_probe" "main" {
  for_each            = { web = 443, inner = 8004 }
  name                = "node"
  loadbalancer_id     = local.balancers[each.key]
  protocol            = "Tcp" # Azure asks over TLS 1.2 at most, and a node takes TLS 1.3 alone
  port                = each.value
  interval_in_seconds = 10
}

resource "azurerm_lb_rule" "main" {
  for_each                       = local.passed
  name                           = each.key
  loadbalancer_id                = local.balancers[each.value.through]
  frontend_ip_configuration_name = each.value.through
  protocol                       = "Tcp"
  frontend_port                  = each.value.port
  backend_port                   = each.value.port
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.main[each.value.through].id]
  probe_id                       = azurerm_lb_probe.main[each.value.through].id
  tcp_reset_enabled              = true
  idle_timeout_in_minutes        = 30
  disable_outbound_snat          = true # each machine has an address of its own for its way out
}

resource "azurerm_dns_a_record" "domain" {
  count               = var.dns_zone == null ? 0 : 1
  name                = var.domain == var.dns_zone.name ? "@" : trimsuffix(var.domain, ".${var.dns_zone.name}")
  zone_name           = var.dns_zone.name
  resource_group_name = var.dns_zone.resource_group
  ttl                 = 300
  records             = [azurerm_public_ip.web.ip_address]
}
