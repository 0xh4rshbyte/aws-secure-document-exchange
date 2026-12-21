# ==========================================
# APPLICATION LOAD BALANCER SECURITY GROUP
# ==========================================

resource "aws_security_group" "alb" {
  name        = "cloudsec-alb-sg"
  description = "Allows traffic only from API Gateway VPC Link"
  vpc_id      = aws_vpc.main.id

  egress = []

  lifecycle {
    ignore_changes = [egress]
  }

  tags = {
    Name        = "cloudsec-alb-sg"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}


# ==========================================
# APPLICATION EC2 SECURITY GROUP
# ==========================================

resource "aws_security_group" "app" {
  name        = "cloudsec-app-sg"
  description = "Allows application traffic only from ALB"
  vpc_id      = aws_vpc.main.id

  egress = []

  lifecycle {
    ignore_changes = [egress]
  }

  tags = {
    Name        = "cloudsec-app-sg"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}


# ==========================================
# API GATEWAY VPC LINK SECURITY GROUP
# ==========================================

resource "aws_security_group" "api_gateway_vpc_link" {
  name        = "cloudsec-api-vpc-link-sg"
  description = "Controls API Gateway VPC Link access to internal ALB"
  vpc_id      = aws_vpc.main.id

  egress = []

  lifecycle {
    ignore_changes = [egress]
  }

  tags = {
    Name        = "cloudsec-api-vpc-link-sg"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}


# ==========================================
# VPC LINK INBOUND RULES
# ==========================================

resource "aws_vpc_security_group_egress_rule" "vpc_link_to_alb" {
  security_group_id = aws_security_group.api_gateway_vpc_link.id

  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"

  description = "Allow VPC Link to reach internal ALB over HTTPS TCP 443"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}


# ==========================================
# ALB INBOUND - ONLY FROM VPC LINK
# ==========================================

resource "aws_vpc_security_group_ingress_rule" "alb_from_vpc_link" {

  #checkov:skip=CKV_AWS_260:Ingress is restricted to the API Gateway VPC Link security group through referenced_security_group_id; no public CIDR ingress is permitted.

  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.api_gateway_vpc_link.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
  description                  = "Allow internal ALB HTTPS TCP 443 only from API Gateway VPC Link security group"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}


# ==========================================
# ALB OUTBOUND - HTTPS TO ECS TASKS
# ==========================================

resource "aws_vpc_security_group_egress_rule" "alb_to_ecs_tasks" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.ecs_tasks.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"

  description = "Allow ALB to reach ECS task ENIs over HTTPS TCP 8080"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}
