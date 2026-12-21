# ==========================================
# LATEST AMAZON LINUX 2023 AMI
# ==========================================

data "aws_ssm_parameter" "amazon_linux_2023" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2023/recommended/image_id"
}


# ==========================================
# EC2 LAUNCH TEMPLATE
# ==========================================

resource "aws_launch_template" "application" {

  name_prefix = "cloudsec-application-"
  description = "Secure launch template for private application instances"

  image_id      = data.aws_ssm_parameter.amazon_linux_2023.value
  instance_type = "t3.small"

  user_data = base64encode(templatefile(
    "${path.module}/../../../scripts/ecs-bootstrap.sh.tftpl",
    {
      ecs_cluster_name = aws_ecs_cluster.application.name
    }
  ))

  network_interfaces {
    device_index                = 0
    associate_public_ip_address = false

    security_groups = [
      aws_security_group.app.id
    ]
  }

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_ssm.name
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 12
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  monitoring {
    enabled = false
  }

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name        = "cloudsec-application-instance"
      Environment = "dev"
      Project     = "AWS-Secure-Infrastructure"
    }
  }

  tag_specifications {
    resource_type = "volume"

    tags = {
      Name        = "cloudsec-application-volume"
      Environment = "dev"
      Project     = "AWS-Secure-Infrastructure"
    }
  }

  tags = {
    Name        = "cloudsec-application-launch-template"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
