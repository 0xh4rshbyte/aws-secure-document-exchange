# Resource blocks assigned to iam-governance.
# Extracted from original iam-ec2.tf; original retained unchanged.

resource "aws_iam_instance_profile" "ec2_ssm" {
  name = "cloudsec-ec2-ssm-profile"
  role = aws_iam_role.ec2_ssm.name

  tags = {
    Name        = "cloudsec-ec2-ssm-profile"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role" "ec2_ssm" {
  permissions_boundary = var.boundary_ec2_ssm_arn
  name                 = "cloudsec-ec2-ssm-role"
  description          = "IAM role for private EC2 instances running ECS container instances"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "ec2.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name        = "cloudsec-ec2-ssm-role"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy_attachment" "ec2_ssm_core" {
  role = aws_iam_role.ec2_ssm.name

  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
