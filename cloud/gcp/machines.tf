# ── Identities: a main machine writes the stores and keeps files, and a worker reads its own store ─────────────────

locals {
  # Secret Manager's names, for a grant on every secret whose name starts so.
  secrets = "projects/${data.google_project.this.number}/secrets/${var.name}"
  allowed = {
    main   = { role = "roles/secretmanager.admin", on = "${local.secrets}-" }
    worker = { role = "roles/secretmanager.secretAccessor", on = "${local.secrets}-workers-" }
  }
}

resource "google_service_account" "machine" {
  for_each     = local.allowed
  account_id   = "${var.name}-${each.key}"
  display_name = "DecentAI: ${each.key} machines"
  depends_on   = [google_project_service.used]
}

resource "google_project_iam_member" "store" {
  for_each = local.allowed
  project  = var.project_id
  role     = each.value.role
  member   = "serviceAccount:${google_service_account.machine[each.key].email}"
  condition {
    title      = "${var.name} ${each.key}"
    expression = "resource.name.startsWith(\"${each.value.on}\")"
  }
}

# ── The machines: two groups over the region's zones, each of which replaces a machine that is lost ─────────────────

locals {
  machines = {
    main   = { count = var.main_machines, type = var.main_machine_type, script = "main.sh", tags = ["node", "main"] }
    worker = { count = var.worker_machines, type = var.worker_machine_type, script = "worker.sh", tags = ["node"] }
  }
}

data "google_compute_image" "ubuntu" {
  for_each = local.machines
  project  = "ubuntu-os-cloud"
  family   = can(regex("^(t2a|c4a|n4a)-", each.value.type)) ? "ubuntu-2404-lts-arm64" : "ubuntu-2404-lts-amd64" # those are ARM
}

resource "google_compute_instance_template" "machine" {
  for_each     = local.machines
  name_prefix  = "${var.name}-${each.key}-"
  machine_type = each.value.type
  tags         = [for tag in each.value.tags : "${var.name}-${tag}"]
  disk {
    source_image = data.google_compute_image.ubuntu[each.key].self_link
    disk_size_gb = 30
    disk_type    = can(regex("^(c4|n4)", each.value.type)) ? "hyperdisk-balanced" : "pd-balanced"
    boot         = true
    auto_delete  = true
  }
  network_interface {
    subnetwork = google_compute_subnetwork.this.id
    access_config {} # its way out, for what it fetches
  }
  service_account {
    email  = google_service_account.machine[each.key].email
    scopes = ["cloud-platform"]
  }
  metadata = {
    user-data = local.filled[each.value.script]
  }
  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_region_instance_group_manager" "machine" {
  for_each           = local.machines
  name               = "${var.name}-${each.key}"
  region             = var.region
  base_instance_name = "${var.name}-${each.key}"
  target_size        = each.value.count
  version {
    instance_template = google_compute_instance_template.machine[each.key].self_link_unique
  }
  # A change of the template is for machines made later: the running ones stay as they are.
  update_policy {
    type                         = "OPPORTUNISTIC"
    minimal_action               = "REPLACE"
    instance_redistribution_type = "NONE"
    max_surge_fixed              = 0
    max_unavailable_fixed        = length(data.google_compute_zones.up.names)
  }
  depends_on = [
    google_project_iam_member.store, google_project_iam_member.nodes, google_storage_bucket_iam_member.main,
    google_secret_manager_secret_version.made
  ]
}

data "google_compute_zones" "up" {
  region     = var.region
  status     = "UP"
  depends_on = [google_project_service.used]
}
