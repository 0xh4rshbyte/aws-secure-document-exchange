# ============================================================
# EC2 IAM ROLE
# ============================================================

resource "aws_iam_role" "ec2_ssm" {
  permissions_boundary = data.aws_iam_policy.boundary_ec2_ssm.arn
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


# ============================================================
# SYSTEMS MANAGER PERMISSIONS
# ============================================================

resource "aws_iam_role_policy_attachment" "ec2_ssm_core" {
  role = aws_iam_role.ec2_ssm.name

  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}


# ============================================================
# EC2 INSTANCE PROFILE
# ============================================================

resource "aws_iam_instance_profile" "ec2_ssm" {
  name = "cloudsec-ec2-ssm-profile"
  role = aws_iam_role.ec2_ssm.name

  tags = {
    Name        = "cloudsec-ec2-ssm-profile"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}


# ============================================================
# OUTPUTS
# ============================================================

output "ec2_iam_role_arn" {
  description = "IAM role ARN assigned to EC2 instances."
  value       = aws_iam_role.ec2_ssm.arn
}

output "ec2_instance_profile_name" {
  description = "Instance profile used by EC2 instances."
  value       = aws_iam_instance_profile.ec2_ssm.name
}
