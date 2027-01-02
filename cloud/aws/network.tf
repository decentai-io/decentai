# ── The network: two subnets, each in a zone of its own, so that the loss of one zone leaves the other ─────────────

data "aws_availability_zones" "open" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

resource "aws_vpc" "this" {
  cidr_block           = "10.80.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = var.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = var.name }
}

resource "aws_subnet" "this" {
  count                   = 2
  vpc_id                  = aws_vpc.this.id
  cidr_block              = "10.80.${count.index}.0/24"
  availability_zone       = data.aws_availability_zones.open.names[count.index]
  map_public_ip_on_launch = true
  tags                    = { Name = "${var.name}-${count.index + 1}" }
  lifecycle {
    ignore_changes = [availability_zone] # a zone that AWS opens later moves nothing
  }
}

resource "aws_route_table" "this" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }
  tags = { Name = var.name }
}

resource "aws_route_table_association" "this" {
  count          = 2
  subnet_id      = aws_subnet.this[count.index].id
  route_table_id = aws_route_table.this.id
}

# ── The firewall: people reach the load balancer, it reaches the edges, and the machines reach each other's nodes ──

resource "aws_security_group" "web" {
  name        = "${var.name}-web"
  description = "The load balancer, which people reach over HTTPS, and HTTP for certificates and redirects"
  vpc_id      = aws_vpc.this.id
  dynamic "ingress" {
    for_each = [443, 80]
    content {
      protocol    = "tcp"
      from_port   = ingress.value
      to_port     = ingress.value
      cidr_blocks = ["0.0.0.0/0"]
    }
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = [aws_vpc.this.cidr_block]
  }
}

resource "aws_security_group" "main" {
  name        = "${var.name}-main"
  description = "The main machines, whose edges the load balancer reaches"
  vpc_id      = aws_vpc.this.id
  dynamic "ingress" {
    for_each = [443, 80, 8008] # 8008: the edge's own port, where the load balancer asks how it is
    content {
      protocol        = "tcp"
      from_port       = ingress.value
      to_port         = ingress.value
      security_groups = [aws_security_group.web.id]
    }
  }
}

resource "aws_security_group" "nodes" {
  name        = "${var.name}-nodes"
  description = "Every machine, and the inner load balancer: they reach the nodes of each other"
  vpc_id      = aws_vpc.this.id
  ingress {
    protocol  = "tcp"
    from_port = 8004
    to_port   = 8009
    self      = true
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "databases" {
  name        = "${var.name}-databases"
  description = "The databases, which the main machines alone reach"
  vpc_id      = aws_vpc.this.id
  ingress {
    protocol        = "tcp"
    from_port       = 27017
    to_port         = 27017
    security_groups = [aws_security_group.main.id]
  }
}

# ── The load balancers: each passes connections on as they come, so that TLS ends at DecentAI's own nodes ──────────

resource "aws_eip" "web" {
  count      = 2
  domain     = "vpc"
  depends_on = [aws_internet_gateway.this]
  tags       = { Name = "${var.name}-${count.index + 1}" }
}

resource "aws_lb" "web" {
  name                             = "${var.name}-web"
  load_balancer_type               = "network"
  security_groups                  = [aws_security_group.web.id]
  enable_cross_zone_load_balancing = true
  dynamic "subnet_mapping" {
    for_each = [0, 1]
    content {
      subnet_id     = aws_subnet.this[subnet_mapping.value].id
      allocation_id = aws_eip.web[subnet_mapping.value].id
    }
  }
}

resource "aws_lb" "inner" {
  name                             = "${var.name}-inner"
  internal                         = true
  load_balancer_type               = "network"
  security_groups                  = [aws_security_group.nodes.id]
  subnets                          = aws_subnet.this[*].id
  enable_cross_zone_load_balancing = true
}

locals {
  # What is passed on: to which port of the main machines, and the port of the node that is asked how it is.
  passed = {
    https       = { through = aws_lb.web.arn, port = 443, asked = 8008 }
    http        = { through = aws_lb.web.arn, port = 80, asked = 8008 }
    controllers = { through = aws_lb.inner.arn, port = 8004, asked = 8004 }
  }
}

resource "aws_lb_target_group" "main" {
  for_each             = local.passed
  name                 = "${var.name}-${each.key}"
  vpc_id               = aws_vpc.this.id
  protocol             = "TCP"
  port                 = each.value.port
  deregistration_delay = 60
  health_check {
    protocol            = "HTTPS"
    port                = each.value.asked
    path                = "/status"
    interval            = 10
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "main" {
  for_each          = local.passed
  load_balancer_arn = each.value.through
  protocol          = "TCP"
  port              = each.value.port
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.main[each.key].arn
  }
}

resource "aws_route53_record" "domain" {
  count   = var.dns_zone == "" ? 0 : 1
  zone_id = var.dns_zone
  name    = var.domain
  type    = "A"
  ttl     = 300
  records = aws_eip.web[*].public_ip
}
