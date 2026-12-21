# ECS task ENIs receive application traffic directly from the ALB.
resource "aws_security_group" "ecs_tasks" {
  name        = "cloudsec-ecs-tasks-sg"
  description = "Restricts ECS task ingress to the internal ALB"
  vpc_id      = aws_vpc.main.id

  egress = []

  lifecycle {
    ignore_changes = [egress]
  }

  tags = {
    Name        = "cloudsec-ecs-tasks-sg"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_vpc_security_group_ingress_rule" "ecs_tasks_from_alb" {
  security_group_id            = aws_security_group.ecs_tasks.id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"

  description = "Allow application traffic only from the internal ALB"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}

resource "aws_vpc_security_group_egress_rule" "ecs_tasks_to_s3" {
  security_group_id = aws_security_group.ecs_tasks.id
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"

  description = "Allow HTTPS to S3 through the gateway endpoint"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}

resource "aws_vpc_security_group_egress_rule" "ecs_tasks_to_dynamodb" {
  security_group_id = aws_security_group.ecs_tasks.id
  prefix_list_id    = aws_vpc_endpoint.dynamodb.prefix_list_id
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"

  description = "Allow HTTPS to DynamoDB through the gateway endpoint"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
  }
}
