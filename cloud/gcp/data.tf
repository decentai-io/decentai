# ── The databases: Firestore with MongoDB compatibility ─────────────────────────────────────────────────────────────
#    Each kind that keeps documents has one of its own, with a login that opens no other. The controllers' holds the
#    deployment's signing key. There is no machine to choose: Google scales it, and asks for what is used.

locals {
  databases = toset(["controller", "monitor", "api"])
  # Where each kind's documents are.
  addresses = {
    for kind in local.databases : kind => join("", [
      "mongodb://nodes:${google_firestore_user_creds.nodes[kind].secure_password}",
      "@${google_firestore_database.this[kind].uid}.${google_firestore_database.this[kind].location_id}.firestore.goog:443",
      "/${google_firestore_database.this[kind].name}?loadBalanced=true&tls=true&retryWrites=false",
    "&authMechanism=SCRAM-SHA-256"])
  }
}

resource "google_firestore_database" "this" {
  for_each                          = local.databases
  name                              = "${var.name}-${each.key}-${random_id.own.hex}"
  location_id                       = var.region
  type                              = "FIRESTORE_NATIVE"
  database_edition                  = "ENTERPRISE"
  point_in_time_recovery_enablement = "POINT_IN_TIME_RECOVERY_ENABLED"
  delete_protection_state           = var.protect ? "DELETE_PROTECTION_ENABLED" : "DELETE_PROTECTION_DISABLED"
  deletion_policy                   = "DELETE"
  depends_on                        = [google_project_service.used]
}

resource "google_firestore_backup_schedule" "daily" {
  for_each  = local.databases
  database  = google_firestore_database.this[each.key].name
  retention = "604800s" # seven days
  daily_recurrence {}
}

resource "google_firestore_user_creds" "nodes" {
  for_each = local.databases
  database = google_firestore_database.this[each.key].name
  name     = "nodes"
}

# A node makes its own indexes, which takes the role of an owner of that database.
resource "google_project_iam_member" "nodes" {
  for_each = local.databases
  project  = var.project_id
  role     = "roles/datastore.owner"
  member   = google_firestore_user_creds.nodes[each.key].resource_identity[0].principal
  condition {
    title      = google_firestore_database.this[each.key].name
    expression = "resource.name == \"projects/${var.project_id}/databases/${google_firestore_database.this[each.key].name}\""
  }
}

# ── The files: a bucket, which the main machines reach with their own identity ─────────────────────────────────────

resource "google_storage_bucket" "files" {
  name                        = "${var.name}-files-${random_id.own.hex}"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = !var.protect
  depends_on                  = [google_project_service.used]
}

resource "google_storage_bucket_iam_member" "main" {
  bucket = google_storage_bucket.files.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.machine["main"].email}"
}

# ── The store: what the nodes start from, in Secret Manager ─────────────────────────────────────────────────────────
#    Here is what this recipe made for them. The rest is written by the machine that the deployment is made on. Its
#    secrets are made here, empty, so that they go when everything else does.

locals {
  made = {
    controller = "CONTROLLER_DATABASE=${local.addresses["controller"]}"
    monitor    = "MONITOR_DATABASE=${local.addresses["monitor"]}"
    api = join("\n", [for name, value in merge(var.api_variables, {
      API_DATABASE = local.addresses["api"]
      API_FILES    = "gs://${google_storage_bucket.files.name}"
    }) : "${name}=${value}"])
  }
  main_kinds = ["controller", "monitor", "api", "edge"]
  items = concat(
    [for kind in keys(local.made) : "main-made-config-${kind}"],
    flatten([for kind in local.main_kinds : [for item in ["controller", "roots", "config-${kind}", "join-key-${kind}"] : "main-${kind}-${item}"]]),
    [for item in concat(["controller", "roots"], [for kind in var.worker_kinds : "config-${kind}"], [for kind in var.worker_kinds : "join-key-${kind}"]) : "workers-${item}"],
  )
}

resource "google_secret_manager_secret" "store" {
  for_each  = toset(local.items)
  secret_id = "${var.name}-${each.key}"
  replication {
    auto {}
  }
  depends_on = [google_project_service.used]
}

resource "google_secret_manager_secret_version" "made" {
  for_each    = local.databases
  secret      = google_secret_manager_secret.store["main-made-config-${each.key}"].id
  secret_data = local.made[each.key]
}
