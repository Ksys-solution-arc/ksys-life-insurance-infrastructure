# Application Load Balancer in front of the KSYS gateway running in EKS.
#   - HTTPS only (TLS 1.3/1.2 policy), certificate for origin.<domain>
#   - reachable only from CloudFront: the security group allows the CloudFront prefix list, and
#     the listener forwards only requests carrying the secret X-Origin-Verify header that
#     CloudFront adds; everything else gets 403
#   - target group of type "ip" named <name_prefix>-kong: traffic goes straight to the Kong pods.
#     Terraform owns the target group; the AWS Load Balancer Controller in EKS only registers the
#     Kong pod IPs in it (TargetGroupBinding in ksys-life-insurance-platform-addon). Health check
#     is Kong's own readiness endpoint, so a pod only gets traffic once its configuration is loaded
#   - access logs to the logs bucket

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

resource "aws_lb" "this" {
  #checkov:skip=CKV2_AWS_28:WAF is attached to CloudFront; the ALB only accepts CloudFront (prefix-list SG + secret header)
  name                       = "${var.name_prefix}-alb"
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [var.security_group_id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true
  enable_deletion_protection = var.deletion_protection
  idle_timeout               = 60

  access_logs {
    bucket  = var.access_logs_bucket
    prefix  = "alb"
    enabled = true
  }
}

resource "aws_lb_target_group" "gateway" {
  #checkov:skip=CKV_AWS_378:TLS ends at the ALB; ALB to the Kong pods is plain HTTP inside the VPC, limited by security groups
  name                 = "${var.name_prefix}-kong"
  target_type          = "ip"
  protocol             = "HTTP"
  port                 = var.gateway_port
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    port                = tostring(var.health_check_port)
    path                = var.health_check_path
    matcher             = "200"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  # The name is fixed: the TargetGroupBinding in the platform-addon repo finds it by name.
  # create_before_destroy lets Terraform switch the listener rule to a replacement target group before deleting the old one
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }
}

resource "aws_lb_listener_rule" "from_cloudfront" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.gateway.arn
  }

  condition {
    http_header {
      http_header_name = "X-Origin-Verify"
      values           = [var.origin_verify_secret]
    }
  }
}
