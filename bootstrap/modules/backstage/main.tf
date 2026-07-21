# Backstage hosting on AWS: ECS Fargate + RDS PostgreSQL + ALB.
# Created only when the root sets deploy_backstage = true (module has count there).
# Reuses the platform network, ECR image, and backstage-task role from U4.

data "aws_region" "current" {}

locals {
  db_name     = "backstage"
  db_username = "backstage"
  db_port     = 5432
  https       = var.acm_certificate_arn != ""

  # ELB (load balancer + target group) names are capped at 32 chars by the AWS API,
  # unlike the SG/ECS/RDS/IAM resources below. var.name can exceed that once the
  # "-alb"/"-tg" suffix is added, so derive a bounded base (28 chars leaves room for
  # the longest suffix; trim any trailing hyphen the truncation might leave).
  lb_base = trimsuffix(substr(var.name, 0, 28), "-")

  # Public URL the portal is reached at. app-config.production.yaml resolves
  # ${APP_BASE_URL}/${BACKEND_BASE_URL} from these; without them app.baseUrl is
  # empty and plugin-app-backend serves nothing at "/" (404). Same scheme+host as
  # the portal_url output.
  scheme   = local.https ? "https" : "http"
  base_url = "${local.scheme}://${aws_lb.this.dns_name}"
}

# ---------------------------------------------------------------------------
# Security groups (deny-by-default; each tier reachable only from the prior)
# ---------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "Backstage ALB: public web ingress"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = var.allowed_ingress_cidrs
  }

  dynamic "ingress" {
    for_each = local.https ? [1] : []
    content {
      description = "HTTPS"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = var.allowed_ingress_cidrs
    }
  }

  egress {
    description = "To ECS tasks"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.name}-alb" })
}

resource "aws_security_group" "ecs" {
  name        = "${var.name}-ecs"
  description = "Backstage ECS tasks: only from the ALB"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Backstage port from ALB"
    from_port       = var.container_port
    to_port         = var.container_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    description = "Outbound (RDS, ECR, AWS APIs)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.name}-ecs" })
}

resource "aws_security_group" "rds" {
  name        = "${var.name}-rds"
  description = "Backstage RDS: only from ECS tasks"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from ECS"
    from_port       = local.db_port
    to_port         = local.db_port
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs.id]
  }

  tags = merge(var.tags, { Name = "${var.name}-rds" })
}

# ---------------------------------------------------------------------------
# Database credentials: random password -> Secrets Manager (Q3=A)
# ---------------------------------------------------------------------------
resource "random_password" "db" {
  length  = 24
  special = false
}

resource "aws_secretsmanager_secret" "db" {
  name        = "platform/${var.name}/db"
  description = "Backstage RDS credentials"
  tags        = var.tags
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username = local.db_username
    password = random_password.db.result
    dbname   = local.db_name
    port     = local.db_port
  })
}

# ---------------------------------------------------------------------------
# RDS PostgreSQL (Q2 = db.t4g.small, encrypted, private, single-AZ)
# ---------------------------------------------------------------------------
resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db"
  subnet_ids = var.private_subnet_ids
  tags       = var.tags
}

# RDS PostgreSQL 15+ defaults to rds.force_ssl=1, which rejects plaintext
# connections. For this single-operator demo we allow unencrypted in-VPC traffic
# (the DB is private, not publicly accessible) so the Backstage pg client connects
# without TLS config. Re-enabling enforced TLS (server force_ssl=1 + client ssl with
# the RDS CA bundle) is tracked as RM-018. force_ssl is a static parameter, so the
# instance reboots to apply it (apply_method = pending-reboot).
resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-pg"
  family      = "postgres${split(".", var.postgres_version)[0]}"

  parameter {
    name         = "rds.force_ssl"
    value        = "0"
    apply_method = "pending-reboot"
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = var.tags
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name}-db"
  engine         = "postgres"
  engine_version = var.postgres_version
  instance_class = var.db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = local.db_name
  username = local.db_username
  password = random_password.db.result
  port     = local.db_port

  db_subnet_group_name   = aws_db_subnet_group.this.name
  parameter_group_name   = aws_db_parameter_group.this.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  multi_az               = false
  publicly_accessible    = false

  # Applying the parameter-group change (rds.force_ssl=0, a static param) requires
  # a reboot; let Terraform apply pending param changes immediately for the demo.
  apply_immediately = true

  backup_retention_period = 1
  skip_final_snapshot     = true
  deletion_protection     = false

  tags = var.tags
}

# ---------------------------------------------------------------------------
# ALB
# ---------------------------------------------------------------------------
resource "aws_lb" "this" {
  name               = "${local.lb_base}-alb"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids

  tags = var.tags
}

resource "aws_lb_target_group" "this" {
  name        = "${local.lb_base}-tg"
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/healthcheck"
    protocol            = "HTTP"
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }

  tags = var.tags
}

# HTTP listener: serves traffic (no cert) OR redirects to HTTPS (cert provided).
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = local.https ? [1] : []
    content {
      type = "redirect"
      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = local.https ? [] : [1]
    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.this.arn
    }
  }
}

resource "aws_lb_listener" "https" {
  count = local.https ? 1 : 0

  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}

# ---------------------------------------------------------------------------
# ECS Fargate service
# ---------------------------------------------------------------------------
resource "aws_ecs_cluster" "this" {
  name = var.name

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = var.tags
}

resource "aws_cloudwatch_log_group" "backstage" {
  name              = "/platform/${var.name}"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

# Execution role: pull image + read the DB secret at task start.
data "aws_iam_policy_document" "exec_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${var.name}-exec"
  assume_role_policy = data.aws_iam_policy_document.exec_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "exec_managed" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "exec_secrets" {
  name = "${var.name}-exec-secrets"
  role = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [aws_secretsmanager_secret.db.arn]
    }]
  })
}

resource "aws_ecs_task_definition" "this" {
  family                   = var.name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.task_cpu
  memory                   = var.task_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = var.task_role_arn

  container_definitions = jsonencode([{
    name      = "backstage"
    image     = var.image_url
    essential = true
    portMappings = [{
      containerPort = var.container_port
      protocol      = "tcp"
    }]
    # Non-secret config (U6 finalizes app-config placeholders around these).
    environment = [
      { name = "POSTGRES_HOST", value = aws_db_instance.this.address },
      { name = "POSTGRES_PORT", value = tostring(local.db_port) },
      { name = "POSTGRES_USER", value = local.db_username },
      { name = "POSTGRES_DB", value = local.db_name },
      { name = "AWS_REGION", value = data.aws_region.current.name },
      { name = "PLATFORM_REQUESTS_REPO", value = var.requests_repo_name },
      # Public base URLs; without these app-config's app.baseUrl is empty and the
      # frontend is not served at "/" (404). Both point at the ALB.
      { name = "APP_BASE_URL", value = local.base_url },
      { name = "BACKEND_BASE_URL", value = local.base_url },
    ]
    # Secret DB password injected from Secrets Manager (Q3=A).
    secrets = [
      { name = "POSTGRES_PASSWORD", valueFrom = "${aws_secretsmanager_secret.db.arn}:password::" },
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.backstage.name
        "awslogs-region"        = data.aws_region.current.name
        "awslogs-stream-prefix" = "backstage"
      }
    }
  }])

  tags = var.tags
}

resource "aws_ecs_service" "this" {
  name            = var.name
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  # Backstage runs DB migrations for ~10 plugins on boot, which takes longer than
  # the ALB unhealthy threshold (5 x 30s) allows from a cold start. Without a grace
  # period ECS kills the task mid-boot for "failed ELB health checks" (clean exit 0)
  # and relaunches it, flapping the service. Ignore ALB health during boot.
  health_check_grace_period_seconds = 300

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.this.arn
    container_name   = "backstage"
    container_port   = var.container_port
  }

  depends_on = [aws_lb_listener.http]

  tags = var.tags
}
