# DecentAI on AWS, for many people: main machines behind a load balancer, workers that run the sessions and the agents'
# programs, and everything that is kept in Amazon's own managed databases and storage. Nothing that matters is on a
# machine: one that is lost is replaced by another. Once it is made, one command on a main machine makes the
# deployment: the outputs say which.

terraform {
  required_version = ">= 1.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0, < 4.0"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { decentai = var.name }
  }
}

data "aws_caller_identity" "this" {}
data "aws_partition" "this" {}

# What the machines write into the store is no resource here: a recipe that is made again under the same name starts
# with a store of its own.
resource "random_id" "store" {
  byte_length = 3
}

locals {
  # The main machines' stores, one for each kind of node that they run and one that is filled here, and the workers'.
  path    = "/decentai/${var.name}-${random_id.store.hex}"
  store   = "aws:${local.path}/main"
  workers = "aws:${local.path}/workers"
  filled = {
    for script in ["main.sh", "worker.sh"] : script => replace(replace(replace(replace(replace(replace(replace(
      file("${path.module}/../machines/${script}"), "@VERSION@", var.decentai_version), "@DOMAIN@", var.domain),
      "@EMAIL@", var.email), "@STORE@", local.store), "@WORKERS@", local.workers),
    "@KINDS@", join(" ", var.worker_kinds)), "@CONTROLLERS@", "${aws_lb.inner.dns_name}:8004")
  }
}
