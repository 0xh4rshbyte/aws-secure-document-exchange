# Resource blocks assigned to workloads.
# Extracted from original autoscaling.tf; original retained unchanged.

resource "aws_autoscaling_group" "application" {
  name                  = "cloudsec-application-asg"
  min_size              = 0
  max_size              = 3
  desired_capacity      = 0
  protect_from_scale_in = true
  vpc_zone_identifier = [
    var.private_subnet_a_id,
    var.private_subnet_b_id
  ]

  health_check_type         = "EC2"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.application.id
    version = aws_launch_template.application.latest_version
  }

  tag {
    key                 = "Name"
    value               = "cloudsec-application-instance"
    propagate_at_launch = true
  }

  tag {
    key                 = "Environment"
    value               = "dev"
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = "AWS-Secure-Infrastructure"
    propagate_at_launch = true
  }

  tag {
    key                 = "AmazonECSManaged"
    value               = "true"
    propagate_at_launch = true
  }

  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage       = 100
      max_healthy_percentage       = 200
      instance_warmup              = 300
      scale_in_protected_instances = "Refresh"
      auto_rollback                = true
      skip_matching                = true
    }
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }
}
