# ECS, CloudWatch Logs, and Secrets Manager interface endpoints span
# both private Availability Zones to avoid a single-AZ endpoint dependency.
# This improves endpoint availability but increases recurring hourly charges.

resource "aws_security_group" "ecs_endpoints" {
  name        = "cloudsec-ecs-endpoints-sg"
  description = "Allows ECS and CloudWatch Logs HTTPS from ECS container instances"
  vpc_id      = aws_vpc.main.id

  egress = []

  tags = {
    Name        = "cloudsec-ecs-endpoints-sg"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_vpc_security_group_ingress_rule" "ecs_endpoints_from_hosts" {
  security_group_id            = aws_security_group.ecs_endpoints.id
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"

  description = "Allow HTTPS from ECS container instances"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}

resource "aws_vpc_security_group_egress_rule" "app_to_ecs_endpoints" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.ecs_endpoints.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"

  description = "Allow ECS agent and CloudWatch Logs endpoint access"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}

resource "aws_vpc_endpoint" "ecs" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.ecs"
  vpc_endpoint_type = "Interface"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]
  security_group_ids  = [aws_security_group.ecs_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name        = "cloudsec-ecs-endpoint"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_vpc_endpoint" "ecs_agent" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.ecs-agent"
  vpc_endpoint_type = "Interface"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]
  security_group_ids  = [aws_security_group.ecs_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name        = "cloudsec-ecs-agent-endpoint"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_vpc_endpoint" "ecs_telemetry" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.ecs-telemetry"
  vpc_endpoint_type = "Interface"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]
  security_group_ids  = [aws_security_group.ecs_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name        = "cloudsec-ecs-telemetry-endpoint"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.logs"
  vpc_endpoint_type = "Interface"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]
  security_group_ids  = [aws_security_group.ecs_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name        = "cloudsec-cloudwatch-logs-endpoint"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_vpc_endpoint" "secretsmanager" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.secretsmanager"
  vpc_endpoint_type = "Interface"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_b.id
  ]
  security_group_ids  = [aws_security_group.ecs_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name        = "cloudsec-secretsmanager-endpoint"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
