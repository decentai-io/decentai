# DecentAI on Google Cloud: a machine that runs a whole deployment, and workers that add runtimes and sandboxes to it.
# Once it is made, one command on the machine makes the deployment: the outputs say which.

terraform {
  required_version = ">= 1.3"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 8.0"
    }
  }
}

provider "google" {
  project = var.project_id
  zone    = var.zone
  region  = local.region
}

data "google_project" "this" {}

locals {
  region = join("-", slice(split("-", var.zone), 0, 2))
  store  = "gcp:${var.project_id}/${var.name}"
  # What the machine puts into the store, and the stack makes beforehand, so that destroying the stack takes it away.
  items = concat(["controller", "roots"], flatten([for kind in var.worker_kinds : ["join-key-${kind}", "config-${kind}"]]))
  # Secret Manager's names, for a grant on every secret of this deployment: those whose name starts with its own.
  prefix = "projects/${data.google_project.this.number}/secrets/${var.name}-"
  arm = {
    machine = substr(var.machine_type, 0, 4) == "t2a-"
    worker  = substr(var.worker_machine_type, 0, 4) == "t2a-"
  }
  filled = {
    for script in ["machine.sh", "worker.sh"] : script => replace(replace(replace(replace(replace(
      file("${path.module}/${script}"), "@VERSION@", var.decentai_version), "@STORE@", local.store),
    "@KINDS@", join(" ", var.worker_kinds)), "@DOMAIN@", var.domain), "@EMAIL@", var.email)
  }
}

resource "google_project_service" "used" {
  for_each           = toset(concat(["compute.googleapis.com", "secretmanager.googleapis.com"], var.dns_zone == "" ? [] : ["dns.googleapis.com"]))
  service            = each.key
  disable_on_destroy = false
}

# ── The network: one subnet ───────────────────────────────────────────────────────────────────────────────────────

resource "google_compute_network" "this" {
  name                    = var.name
  auto_create_subnetworks = false
  depends_on              = [google_project_service.used]
}

resource "google_compute_subnetwork" "this" {
  name          = var.name
  network       = google_compute_network.this.id
  region        = local.region
  ip_cidr_range = "10.80.0.0/24"
}

# ── The firewall: people reach the machine's edge, SSH comes from where you say, and the machines reach each other's
#    nodes, and nothing else does ──────────────────────────────────────────────────────────────────────────────────

resource "google_compute_firewall" "web" {
  name          = "${var.name}-web"
  network       = google_compute_network.this.id
  description   = "The DecentAI edge, which people reach over HTTPS, and HTTP for certificates and redirects"
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["${var.name}-machine"]
  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

resource "google_compute_firewall" "nodes" {
  name        = "${var.name}-nodes"
  network     = google_compute_network.this.id
  description = "DecentAI machines, which reach the nodes of each other"
  source_tags = ["${var.name}-node"]
  target_tags = ["${var.name}-node"]
  allow {
    protocol = "tcp"
    ports    = ["8004-8009"]
  }
}

resource "google_compute_firewall" "ssh" {
  name          = "${var.name}-ssh"
  network       = google_compute_network.this.id
  description   = "SSH to the DecentAI machines"
  source_ranges = var.ssh_source_ranges
  target_tags   = ["${var.name}-node"]
  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# ── The store: secrets that the machine writes and the workers read, each with its own service account ─────────────

resource "google_secret_manager_secret" "store" {
  for_each  = toset(local.items)
  secret_id = "${var.name}-${each.key}"
  replication {
    auto {}
  }
  depends_on = [google_project_service.used]
}

resource "google_service_account" "machine" {
  account_id   = "${var.name}-machine"
  display_name = "DecentAI machine: writes the store"
}

resource "google_service_account" "worker" {
  account_id   = "${var.name}-worker"
  display_name = "DecentAI worker: reads the store"
}

resource "google_project_iam_member" "machine_writes" {
  project = var.project_id
  role    = "roles/secretmanager.admin"
  member  = "serviceAccount:${google_service_account.machine.email}"
  condition {
    title      = "${var.name} secrets"
    expression = "resource.name.startsWith(\"${local.prefix}\")"
  }
}

resource "google_project_iam_member" "workers_read" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.worker.email}"
  condition {
    title      = "${var.name} secrets"
    expression = "resource.name.startsWith(\"${local.prefix}\")"
  }
}

# ── The machine: every kind of node, once `decentai install` is run on it ───────────────────────────────────────

data "google_compute_image" "machine" {
  project = "ubuntu-os-cloud"
  family  = local.arm.machine ? "ubuntu-2404-lts-arm64" : "ubuntu-2404-lts-amd64"
}

resource "google_compute_address" "machine" {
  name       = "${var.name}-machine"
  region     = local.region
  depends_on = [google_project_service.used]
}

resource "google_compute_instance" "machine" {
  name                      = "${var.name}-machine"
  machine_type              = var.machine_type
  zone                      = var.zone
  tags                      = ["${var.name}-machine", "${var.name}-node"]
  allow_stopping_for_update = true
  boot_disk {
    initialize_params {
      image = data.google_compute_image.machine.self_link
      size  = var.disk_size
      type  = "pd-balanced"
    }
  }
  network_interface {
    subnetwork = google_compute_subnetwork.this.id
    access_config {
      nat_ip = google_compute_address.machine.address
    }
  }
  service_account {
    email  = google_service_account.machine.email
    scopes = ["cloud-platform"]
  }
  metadata = {
    user-data = local.filled["machine.sh"]
  }
  lifecycle {
    # A newer Ubuntu image would make the machine anew, without the deployment.
    ignore_changes = [boot_disk[0].initialize_params[0].image]
  }
  # Made after the store and its grant, and so destroyed before them: nothing writes the store once it is gone.
  depends_on = [google_secret_manager_secret.store, google_project_iam_member.machine_writes]
}

resource "google_dns_record_set" "domain" {
  count        = var.dns_zone == "" ? 0 : 1
  managed_zone = var.dns_zone
  name         = "${var.domain}."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_address.machine.address]
}

# ── Workers: runtimes and sandboxes, which start from the store ──────────────────────────────────────────────────

data "google_compute_image" "worker" {
  project = "ubuntu-os-cloud"
  family  = local.arm.worker ? "ubuntu-2404-lts-arm64" : "ubuntu-2404-lts-amd64"
}

resource "google_compute_instance_template" "worker" {
  name_prefix  = "${var.name}-worker-"
  machine_type = var.worker_machine_type
  tags         = ["${var.name}-node"]
  disk {
    source_image = data.google_compute_image.worker.self_link
    disk_size_gb = 30
    disk_type    = "pd-balanced"
    boot         = true
    auto_delete  = true
  }
  network_interface {
    subnetwork = google_compute_subnetwork.this.id
    # An address of its own, for what it fetches: the subnet has no other way out.
    access_config {}
  }
  service_account {
    email  = google_service_account.worker.email
    scopes = ["cloud-platform"]
  }
  metadata = {
    user-data = local.filled["worker.sh"]
  }
  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_instance_group_manager" "workers" {
  name               = "${var.name}-workers"
  zone               = var.zone
  base_instance_name = "${var.name}-worker"
  target_size        = var.workers
  version {
    instance_template = google_compute_instance_template.worker.self_link_unique
  }
  # A new template, as a newer Ubuntu image makes, is for workers made later: the running ones stay.
  update_policy {
    type                  = "OPPORTUNISTIC"
    minimal_action        = "REPLACE"
    max_surge_fixed       = 1
    max_unavailable_fixed = 0
  }
  depends_on = [google_secret_manager_secret.store, google_project_iam_member.workers_read]
}
