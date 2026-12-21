# Resource blocks assigned to workloads.
# Extracted from original alb.tf; original retained unchanged.

resource "aws_lb" "application" {

  #checkov:skip=CKV2_AWS_20:The ALB exposes only an HTTPS listener on port 443; no HTTP listener exists, so an HTTP-to-HTTPS redirect is not applicable.

  name               = "cloudsec-application-alb"
  internal           = true
  load_balancer_type = "application"

  security_groups = [
    var.alb_security_group_id
  ]

  subnets = [
    var.private_subnet_a_id,
    var.private_subnet_b_id
  ]

  drop_invalid_header_fields = true

  access_logs {
    bucket  = var.s3_access_logs_bucket_name
    prefix  = "alb"
    enabled = true
  }

  enable_deletion_protection = true

  tags = {
    Name        = "cloudsec-application-alb"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }


}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.application.arn

  port            = 443
  protocol        = "HTTPS"
  ssl_policy      = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn = data.aws_acm_certificate.internal_alb.arn

  lifecycle {
    create_before_destroy = true
  }

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.application.arn
  }
}

resource "aws_lb_target_group" "application" {

  name        = "cloudsec-application-tg"
  port        = 8080
  protocol    = "HTTPS"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    enabled             = true
    protocol            = "HTTPS"
    path                = "/health"
    port                = "traffic-port"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200"
  }

  tags = {
    Name        = "cloudsec-application-tg"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
