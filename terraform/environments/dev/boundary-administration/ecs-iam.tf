# Resource blocks assigned to boundary-administration.
# Extracted from original ecs-iam.tf; original retained unchanged.

resource "aws_iam_policy" "boundary_ecs_execution" {
  name        = "CloudSec-Boundary-cloudsec-ecs-task-execution"
  description = "Permissions boundary for ECS task execution role"
  policy      = module.shared_iam_policy_documents.ecs_execution_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-ecs-task-execution"
  }
}

resource "aws_iam_policy" "boundary_ecs_task" {
  name        = "CloudSec-Boundary-cloudsec-ecs-application-task"
  description = "Permissions boundary for ECS application task role"
  policy      = module.shared_iam_policy_documents.ecs_application_permissions_json

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "CloudSec-Boundary-cloudsec-ecs-application-task"
  }
}
