# Resource blocks assigned to workloads.
# Extracted from original ecs.tf; original retained unchanged.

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
  cluster_name = var.ecs_cluster_name

  capacity_providers = [
    aws_ecs_capacity_provider.application.name
  ]

  default_capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.application.name
    weight            = 1
    base              = 0
  }
}

resource "aws_ecs_service" "application" {
  name            = "cloudsec-document-api"
  cluster         = var.ecs_cluster_id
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
      var.private_subnet_a_id,
      var.private_subnet_b_id
    ]

    security_groups  = [var.ecs_tasks_security_group_id]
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
  ]

  tags = {
    Name        = "cloudsec-document-api-service"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_ecs_task_definition" "application" {
  family                   = "cloudsec-document-api"
  network_mode             = "awsvpc"
  requires_compatibilities = ["EC2"]
  cpu                      = "512"
  memory                   = "768"

  execution_role_arn = var.ecs_task_execution_role_arn
  task_role_arn      = var.ecs_task_role_arn

  container_definitions = jsonencode([local.ecs_application_container_definition])



  tags = {
    Name        = "cloudsec-document-api-task"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
