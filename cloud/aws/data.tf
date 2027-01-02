# ── The databases: Amazon DocumentDB, which speaks MongoDB's language ───────────────────────────────────────────────
#    The controllers have one of their own: it holds the deployment's signing key. The monitors and the api nodes share
#    the other.

resource "aws_docdb_subnet_group" "this" {
  name       = var.name
  subnet_ids = aws_subnet.this[*].id
}

resource "random_password" "database" {
  for_each = local.databases
  length   = 40
  special  = false
}

locals {
  databases = toset(["controllers", "others"])
  # Where each kind's documents are: its own database on one of the two.
  addresses = {
    for kind, cluster in { controller = "controllers", monitor = "others", api = "others" } :
    kind => join("", ["mongodb://decentai:${random_password.database[cluster].result}@",
    "${aws_docdb_cluster.this[cluster].endpoint}:27017/${kind}?replicaSet=rs0&retryWrites=false"])
  }
}

resource "aws_docdb_cluster" "this" {
  for_each                  = local.databases
  cluster_identifier        = "${var.name}-${each.key}"
  engine                    = "docdb"
  engine_version            = "8.0.3"
  master_username           = "decentai"
  master_password           = random_password.database[each.key].result
  db_subnet_group_name      = aws_docdb_subnet_group.this.name
  vpc_security_group_ids    = [aws_security_group.databases.id]
  storage_encrypted         = true
  backup_retention_period   = 7
  deletion_protection       = var.protect
  skip_final_snapshot       = !var.protect
  final_snapshot_identifier = var.protect ? "${var.name}-${each.key}-${random_id.store.hex}" : null
  apply_immediately         = true
  serverless_v2_scaling_configuration {
    min_capacity = var.database_capacity.least
    max_capacity = var.database_capacity.most
  }
  lifecycle {
    ignore_changes = [engine_version] # Amazon takes a cluster to a newer one by itself
  }
}

resource "aws_docdb_cluster_instance" "this" {
  for_each = {
    for each in setproduct(local.databases, range(var.database_instances)) : "${each[0]}-${each[1] + 1}" => each[0]
  }
  identifier         = "${var.name}-${each.key}"
  cluster_identifier = aws_docdb_cluster.this[each.value].id
  instance_class     = "db.serverless"
}

# ── The files: a bucket ────────────────────────────────────────────────────────────────────────────────────────────

resource "aws_s3_bucket" "files" {
  bucket_prefix = "${var.name}-files-"
  force_destroy = !var.protect
}

resource "aws_s3_bucket_public_access_block" "files" {
  bucket                  = aws_s3_bucket.files.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── The store: what the nodes start from, in the Parameter Store ────────────────────────────────────────────────────
#    Here is what this recipe made for them. The rest is written by the machine that the deployment is made on.

resource "aws_ssm_parameter" "made" {
  for_each = {
    controller = "CONTROLLER_DATABASE=${local.addresses["controller"]}"
    monitor    = "MONITOR_DATABASE=${local.addresses["monitor"]}"
    api = join("\n", [for name, value in merge(var.api_variables, {
      API_DATABASE     = local.addresses["api"]
      API_FILES        = "s3://${aws_s3_bucket.files.bucket}"
      API_FILES_REGION = var.region
    }) : "${name}=${value}"])
  }
  name  = "${local.path}/main-made/config-${each.key}"
  type  = "SecureString"
  value = each.value
}
