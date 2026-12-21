resource "aws_ecs_cluster" "application" {

  #checkov:skip=CKV_AWS_65:Container Insights is deliberately disabled to control CloudWatch metrics and log ingestion costs in the credit-limited development environment; application logs and existing monitoring remain enabled.

  name = "cloudsec-application-cluster"

  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = {
    Name        = "cloudsec-application-cluster"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_ecs_capacity_provider" "application" {
  name = "cloudsec-application-capacity-provider"

  auto_scaling_group_provider {
    auto_scaling_group_arn = aws_autoscaling_group.application.arn

    managed_scaling {
      status                    = "ENABLED"
      target_capacity           = 90
      minimum_scaling_step_size = 1
      maximum_scaling_step_size = 1
      instance_warmup_period    = 300
    }

    managed_termination_protection = "ENABLED"
    managed_draining               = "ENABLED"
  }

  tags = {
    Name        = "cloudsec-application-capacity-provider"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_ecs_cluster_capacity_providers" "application" {
  cluster_name = aws_ecs_cluster.application.name

  capacity_providers = [
    aws_ecs_capacity_provider.application.name
  ]

  default_capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.application.name
    weight            = 1
    base              = 0
  }
}

resource "aws_cloudwatch_log_group" "ecs_application" {
  name              = "/aws/ecs/cloudsec-document-api"
  retention_in_days = 365
  kms_key_id        = aws_kms_key.application_logs.arn

  tags = {
    Name        = "cloudsec-ecs-application-logs"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

locals {
  ecs_application_container_definition = {
    name      = "cloudsec-document-api"
    image     = var.application_image_digest == null ? "${aws_ecr_repository.document_api.repository_url}:deployment-pending" : "${aws_ecr_repository.document_api.repository_url}@${var.application_image_digest}"
    essential = true
    cpu       = 512
    memory    = 512
    user      = "10001:10001"

    portMappings = [
      {
        containerPort = 8080
        hostPort      = 8080
        protocol      = "tcp"
      }
    ]

    readonlyRootFilesystem = true

    linuxParameters = {
      capabilities = {
        drop = ["ALL"]
      }

      initProcessEnabled = true
      maxSwap            = 0
      sharedMemorySize   = 64

      tmpfs = [
        {
          containerPath = "/tmp"
          size          = 64
          mountOptions  = ["noexec", "nosuid", "nodev"]
        }
      ]
    }

    dockerSecurityOptions = ["no-new-privileges:true"]

    mountPoints = []

    secrets = [
      {
        name      = "ECS_TLS_BUNDLE"
        valueFrom = aws_secretsmanager_secret.ecs_tls.arn
      }
    ]

    environment = [
      { name = "APP_NAME", value = "Secure Multi-Tenant Document Exchange Platform" },
      { name = "APP_VERSION", value = "0.1.0" },
      { name = "ENVIRONMENT", value = "development" },
      { name = "DEBUG", value = "false" },
      { name = "LOG_LEVEL", value = "INFO" },
      { name = "AWS_REGION", value = "ap-south-1" },
      { name = "SUBMISSIONS_TABLE_NAME", value = aws_dynamodb_table.submissions.name },
      { name = "MEMBERSHIPS_TABLE_NAME", value = aws_dynamodb_table.tenant_memberships.name },
      { name = "TENANTS_TABLE_NAME", value = aws_dynamodb_table.tenants.name },
      { name = "AUDIT_EVENTS_TABLE_NAME", value = aws_dynamodb_table.audit_events.name },
      { name = "INVITATIONS_TABLE_NAME", value = aws_dynamodb_table.invitations.name },
      { name = "DOCUMENTS_BUCKET_NAME", value = aws_s3_bucket.application.id },
      { name = "DOCUMENTS_KMS_KEY_ARN", value = aws_kms_key.application.arn },
      { name = "COGNITO_REGION", value = "ap-south-1" },
      { name = "COGNITO_USER_POOL_ID", value = aws_cognito_user_pool.application.id },
      { name = "COGNITO_API_CLIENT_ID", value = aws_cognito_user_pool_client.browser_oidc.id },
      { name = "CORS_ALLOWED_ORIGINS", value = jsonencode([local.frontend_origin]) },
      { name = "JWKS_BUCKET_NAME", value = aws_s3_bucket.identity_metadata.id },
      { name = "JWKS_OBJECT_KEY", value = "security/jwks.json" },
      { name = "API_GATEWAY_STAGE_PREFIX", value = "" }
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs_application.name
        awslogs-region        = "ap-south-1"
        awslogs-stream-prefix = "application"
      }
    }

    healthCheck = {
      command     = ["CMD", "python", "-m", "app.tls_healthcheck"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 60
    }
  }
}

resource "aws_ecs_task_definition" "application" {
  family                   = "cloudsec-document-api"
  network_mode             = "awsvpc"
  requires_compatibilities = ["EC2"]
  cpu                      = "512"
  memory                   = "768"

  execution_role_arn = aws_iam_role.ecs_task_execution.arn
  task_role_arn      = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([local.ecs_application_container_definition])

  depends_on = [
    aws_cloudwatch_log_group.ecs_application
  ]

  tags = {
    Name        = "cloudsec-document-api-task"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_ecs_service" "application" {
  name            = "cloudsec-document-api"
  cluster         = aws_ecs_cluster.application.id
  task_definition = aws_ecs_task_definition.application.arn
  desired_count   = var.application_image_digest == null ? 0 : 1

  capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.application.name
    weight            = 1
    base              = 0
  }

  ordered_placement_strategy {
    type  = "binpack"
    field = "memory"
  }

  ordered_placement_strategy {
    type  = "spread"
    field = "attribute:ecs.availability-zone"
  }

  placement_constraints {
    type = "distinctInstance"
  }

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 300

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets = [
      aws_subnet.private_a.id,
      aws_subnet.private_b.id
    ]

    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.application.arn
    container_name   = "cloudsec-document-api"
    container_port   = 8080
  }

  depends_on = [
    aws_ecs_cluster_capacity_providers.application,
    aws_lb_listener.https,
    aws_vpc_endpoint.ecs,
    aws_vpc_endpoint.ecs_agent,
    aws_vpc_endpoint.ecs_telemetry,
    aws_vpc_endpoint.logs,
    aws_vpc_endpoint.secretsmanager
  ]

  tags = {
    Name        = "cloudsec-document-api-service"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
