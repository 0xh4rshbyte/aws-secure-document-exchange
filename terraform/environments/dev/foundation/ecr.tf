# Resource blocks assigned to foundation.
# Extracted from original ecr.tf; original retained unchanged.

resource "aws_ecr_lifecycle_policy" "document_api" {
  repository = aws_ecr_repository.document_api.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 7 days"

        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }

        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Retain the 10 most recent tagged images"

        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["*"]
          countType      = "imageCountMoreThan"
          countNumber    = 10
        }

        action = {
          type = "expire"
        }
      }
    ]
  })
}

resource "aws_ecr_repository" "document_api" {
  name                 = "cloudsec-document-api"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
  }

  tags = {
    Name        = "cloudsec-document-api"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
