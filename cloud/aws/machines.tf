# ── Identities: a main machine writes the stores and keeps files, and a worker reads its own store ─────────────────

data "aws_iam_policy_document" "machine" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

locals {
  stores = "arn:${data.aws_partition.this.partition}:ssm:${var.region}:${data.aws_caller_identity.this.account_id}:parameter${local.path}"
  allowed = {
    main = [
      { actions = ["ssm:GetParameters", "ssm:PutParameter"], on = ["${local.stores}/*"] },
      { actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload"], on = ["${aws_s3_bucket.files.arn}/*"] },
      { actions = ["s3:ListBucket"], on = [aws_s3_bucket.files.arn] },
    ]
    worker = [
      { actions = ["ssm:GetParameters"], on = ["${local.stores}/workers/*"] },
    ]
  }
}

resource "aws_iam_role" "machine" {
  for_each           = local.allowed
  name_prefix        = "${var.name}-${each.key}-"
  assume_role_policy = data.aws_iam_policy_document.machine.json
}

resource "aws_iam_role_policy" "machine" {
  for_each = local.allowed
  name     = "decentai"
  role     = aws_iam_role.machine[each.key].id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [for each in each.value : { Effect = "Allow", Action = each.actions, Resource = each.on }]
  })
}

# A shell on a machine, through Session Manager: no port is open for one.
resource "aws_iam_role_policy_attachment" "sessions" {
  for_each   = local.allowed
  role       = aws_iam_role.machine[each.key].name
  policy_arn = "arn:${data.aws_partition.this.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "machine" {
  for_each    = local.allowed
  name_prefix = "${var.name}-${each.key}-"
  role        = aws_iam_role.machine[each.key].name
}

# ── The machines: two scaling groups, each of which replaces a machine that is lost ────────────────────────────────

locals {
  machines = {
    main = {
      count  = var.main_machines, type = var.main_machine_type, script = "main.sh"
      groups = [aws_security_group.nodes.id, aws_security_group.main.id]
    }
    worker = {
      count  = var.worker_machines, type = var.worker_machine_type, script = "worker.sh"
      groups = [aws_security_group.nodes.id]
    }
  }
}

data "aws_ec2_instance_type" "machine" {
  for_each      = local.machines
  instance_type = each.value.type
}

data "aws_ssm_parameter" "ubuntu" {
  for_each = local.machines
  name = join("/", ["/aws/service/canonical/ubuntu/server/24.04/stable/current",
  contains(data.aws_ec2_instance_type.machine[each.key].supported_architectures, "arm64") ? "arm64" : "amd64", "hvm/ebs-gp3/ami-id"])
}

resource "aws_launch_template" "machine" {
  for_each               = local.machines
  name_prefix            = "${var.name}-${each.key}-"
  image_id               = nonsensitive(data.aws_ssm_parameter.ubuntu[each.key].value)
  instance_type          = each.value.type
  user_data              = base64encode(local.filled[each.value.script])
  update_default_version = true
  iam_instance_profile {
    arn = aws_iam_instance_profile.machine[each.key].arn
  }
  network_interfaces {
    associate_public_ip_address = true # its way out, for what it fetches
    security_groups             = each.value.groups
  }
  # IMDSv2, reached from the nodes' containers too: one hop more than the machine itself.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }
  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size = 30
      volume_type = "gp3"
      encrypted   = true
    }
  }
  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.name}-${each.key}", decentai = var.name }
  }
}

# A change of the template is for machines made later: the running ones stay as they are.
resource "aws_autoscaling_group" "machine" {
  for_each            = local.machines
  name                = "${var.name}-${each.key}"
  min_size            = each.value.count
  max_size            = each.value.count
  desired_capacity    = each.value.count
  vpc_zone_identifier = aws_subnet.this[*].id
  health_check_type   = "EC2" # a node that isn't well is its own container's to start again: the machine stays
  target_group_arns   = each.key == "main" ? [for group in aws_lb_target_group.main : group.arn] : []
  launch_template {
    id      = aws_launch_template.machine[each.key].id
    version = aws_launch_template.machine[each.key].latest_version
  }
  depends_on = [
    aws_route_table_association.this, aws_iam_role_policy.machine, aws_iam_role_policy_attachment.sessions,
    aws_docdb_cluster_instance.this, aws_ssm_parameter.made
  ]
}
