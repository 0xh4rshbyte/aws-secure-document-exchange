# ==========================================
# INTERNAL ALB CERTIFICATE
# ==========================================

# Import the private certificate into ACM in ap-south-1 before deployment.
# Its SAN must contain alb.cloudsec.internal.
data "aws_acm_certificate" "internal_alb" {
  domain      = "alb.cloudsec.internal"
  statuses    = ["ISSUED"]
  most_recent = true
}

# Preserve the existing listener state address during migration.
moved {
  from = aws_lb_listener.http
  to   = aws_lb_listener.https
}

# ==========================================
# INTERNAL APPLICATION LOAD BALANCER
# ==========================================

resource "aws_lb" "application" {

  #checkov:skip=CKV2_AWS_20:The ALB exposes only an HTTPS listener on port 443; no HTTP listener exists, so an HTTP-to-HTTPS redirect is not applicable.

  name               = "cloudsec-application-alb"
  internal           = true
  load_balancer_type = "application"

  security_groups = [
    aws_security_group.alb.id
  ]

  subnets = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]

  drop_invalid_header_fields = true

  access_logs {
    bucket  = aws_s3_bucket.s3_access_logs.id
    prefix  = "alb"
    enabled = true
  }

  enable_deletion_protection = true

  tags = {
    Name        = "cloudsec-application-alb"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}


# ==========================================
# APPLICATION TARGET GROUP
# ==========================================

resource "aws_lb_target_group" "application" {

  name        = "cloudsec-application-tg"
  port        = 8080
  protocol    = "HTTPS"
  vpc_id      = aws_vpc.main.id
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


# ==========================================
# INTERNAL HTTPS LISTENER
# ==========================================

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


# ==========================================
# ALB OUTPUTS
# ==========================================

output "application_alb_dns_name" {
  description = "Private DNS name of the internal application load balancer."
  value       = aws_lb.application.dns_name
}

output "application_alb_arn" {
  description = "ARN of the internal application load balancer."
  value       = aws_lb.application.arn
}
