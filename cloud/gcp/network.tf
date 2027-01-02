# ── The network: one subnet, which is in every zone of the region ──────────────────────────────────────────────────

resource "google_compute_network" "this" {
  name                    = var.name
  auto_create_subnetworks = false
  depends_on              = [google_project_service.used]
}

resource "google_compute_subnetwork" "this" {
  name                     = var.name
  network                  = google_compute_network.this.id
  region                   = var.region
  ip_cidr_range            = "10.80.0.0/20"
  private_ip_google_access = true
}

# ── The firewall: people reach the edges, the machines reach each other's nodes, and a shell comes through IAP ──────

locals {
  asking = ["35.191.0.0/16", "130.211.0.0/22", "209.85.152.0/22", "209.85.204.0/22"] # Google's health checks
  let_in = {
    web    = { ports = ["80", "443"], from = ["0.0.0.0/0"], to = "main", what = "People, over HTTPS, and HTTP for certificates and redirects" }
    asking = { ports = ["8004", "8008"], from = local.asking, to = "main", what = "The load balancers, which ask how the nodes are" }
    shells = { ports = ["22"], from = ["35.235.240.0/20"], to = "node", what = "A shell on a machine, through IAP" }
  }
}

resource "google_compute_firewall" "let_in" {
  for_each      = local.let_in
  name          = "${var.name}-${each.key}"
  network       = google_compute_network.this.id
  description   = each.value.what
  source_ranges = each.value.from
  target_tags   = ["${var.name}-${each.value.to}"]
  allow {
    protocol = "tcp"
    ports    = each.value.ports
  }
}

resource "google_compute_firewall" "nodes" {
  name        = "${var.name}-nodes"
  network     = google_compute_network.this.id
  description = "The machines, which reach the nodes of each other"
  source_tags = ["${var.name}-node"]
  target_tags = ["${var.name}-node"]
  allow {
    protocol = "tcp"
    ports    = ["8004-8009"]
  }
}

# ── The load balancers: each passes connections on as they come, so that TLS ends at DecentAI's own nodes ──────────

resource "google_compute_address" "web" {
  name       = "${var.name}-web"
  region     = var.region
  depends_on = [google_project_service.used]
}

resource "google_compute_address" "inner" {
  name         = "${var.name}-inner"
  region       = var.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.this.id
}

locals {
  # What is passed on: to which ports of the main machines, and the port of the node that is asked how it is.
  passed = {
    web   = { scheme = "EXTERNAL", address = google_compute_address.web.address, ports = ["80", "443"], asked = 8008 }
    inner = { scheme = "INTERNAL", address = google_compute_address.inner.address, ports = ["8004"], asked = 8004 }
  }
}

resource "google_compute_region_health_check" "main" {
  for_each            = local.passed
  name                = "${var.name}-${each.key}"
  region              = var.region
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 2
  tcp_health_check { # Google asks over TLS 1.2 at most, and a node takes TLS 1.3 alone
    port = each.value.asked
  }
  depends_on = [google_project_service.used]
}

resource "google_compute_region_backend_service" "main" {
  for_each              = local.passed
  name                  = "${var.name}-${each.key}"
  region                = var.region
  protocol              = "TCP"
  load_balancing_scheme = each.value.scheme
  health_checks         = [google_compute_region_health_check.main[each.key].id]
  backend {
    group          = google_compute_region_instance_group_manager.machine["main"].instance_group
    balancing_mode = "CONNECTION"
  }
  connection_draining_timeout_sec = 60
}

resource "google_compute_forwarding_rule" "main" {
  for_each              = local.passed
  name                  = "${var.name}-${each.key}"
  region                = var.region
  ip_protocol           = "TCP"
  load_balancing_scheme = each.value.scheme
  ip_address            = each.value.address
  ports                 = each.value.ports
  backend_service       = google_compute_region_backend_service.main[each.key].id
  network               = each.value.scheme == "INTERNAL" ? google_compute_network.this.id : null
  subnetwork            = each.value.scheme == "INTERNAL" ? google_compute_subnetwork.this.id : null
}

resource "google_dns_record_set" "domain" {
  count        = var.dns_zone == "" ? 0 : 1
  managed_zone = var.dns_zone
  name         = "${var.domain}."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_address.web.address]
}
