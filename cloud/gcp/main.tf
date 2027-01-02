# DecentAI on Google Cloud, for many people: main machines behind a load balancer, workers that run the sessions and
# the agents' programs, and everything that is kept in Google's own managed databases and storage. Nothing that matters
# is on a machine: one that is lost is replaced by another. Once it is made, one command on a main machine makes the
# deployment: the outputs say which.

terraform {
  required_version = ">= 1.3"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0, < 9.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0, < 4.0"
    }
  }
}

provider "google" {
  project        = var.project_id
  region         = var.region
  default_labels = { decentai = var.name }
}

data "google_project" "this" {}

resource "random_id" "own" {
  byte_length = 3
}

locals {
  # The main machines' stores, one for each kind of node that they run and one that is filled here, and the workers'.
  store   = "gcp:${var.project_id}/${var.name}-main"
  workers = "gcp:${var.project_id}/${var.name}-workers"
  filled = {
    for script in ["main.sh", "worker.sh"] : script => replace(replace(replace(replace(replace(replace(replace(
      file("${path.module}/../machines/${script}"), "@VERSION@", var.decentai_version), "@DOMAIN@", var.domain),
      "@EMAIL@", var.email), "@STORE@", local.store), "@WORKERS@", local.workers),
    "@KINDS@", join(" ", var.worker_kinds)), "@CONTROLLERS@", "${google_compute_address.inner.address}:8004")
  }
}

resource "google_project_service" "used" {
  for_each = toset(concat(["compute.googleapis.com", "secretmanager.googleapis.com", "firestore.googleapis.com",
  "storage.googleapis.com", "iam.googleapis.com"], var.dns_zone == "" ? [] : ["dns.googleapis.com"]))
  service            = each.key
  disable_on_destroy = false
}
