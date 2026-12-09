# Traffic is allowed only along this path:
#
#   CloudFront --443--> ALB --8000/8100--> Kong pods (on the EKS nodes) --5432--> RDS
#
#   alb   443 in from the CloudFront origin-facing prefix list only; out to Kong proxy + status ports
#   eks   (cluster SG created by EKS, also used by pod IPs) gets Kong proxy + status ports from the ALB
#   rds   5432 in from the EKS cluster SG only; no outbound rules
#   cache 6379 in from the EKS cluster SG only (Kong data planes); no outbound rules

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

locals {
  kong_ports = {
    proxy  = var.gateway_port
    status = var.gateway_health_check_port
  }
}

data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

# ---------------------------------------------------------------------------------------------
# ALB
# ---------------------------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  #checkov:skip=CKV2_AWS_5:Attached to the ALB in modules/alb; Checkov cannot follow the module output
  name        = "${var.name_prefix}-alb"
  description = "ALB: HTTPS from CloudFront only"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-alb"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_https_from_cloudfront" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from CloudFront edge locations"
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "alb_to_kong" {
  for_each = local.kong_ports

  security_group_id            = aws_security_group.alb.id
  description                  = "To the Kong ${each.key} port on the Kong pods"
  referenced_security_group_id = var.eks_cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = each.value
  to_port                      = each.value
}

# ---------------------------------------------------------------------------------------------
# EKS nodes (rule added to the cluster security group EKS manages)
# ---------------------------------------------------------------------------------------------
resource "aws_vpc_security_group_ingress_rule" "kong_from_alb" {
  for_each = local.kong_ports

  security_group_id            = var.eks_cluster_security_group_id
  description                  = "Kong ${each.key} port from the ALB"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = each.value
  to_port                      = each.value
}

# ---------------------------------------------------------------------------------------------
# RDS
# ---------------------------------------------------------------------------------------------
resource "aws_security_group" "rds" {
  #checkov:skip=CKV2_AWS_5:Attached to the RDS instance in modules/rds; Checkov cannot follow the module output
  name        = "${var.name_prefix}-rds"
  description = "PostgreSQL from the EKS nodes only"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-rds"
  }
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_nodes" {
  security_group_id            = aws_security_group.rds.id
  description                  = "PostgreSQL from EKS pods and nodes"
  referenced_security_group_id = var.eks_cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

# ---------------------------------------------------------------------------------------------
# ElastiCache (Valkey) for Kong rate limiting
# ---------------------------------------------------------------------------------------------
resource "aws_security_group" "cache" {
  #checkov:skip=CKV2_AWS_5:Attached to the ElastiCache replication group in modules/elasticache; Checkov cannot follow the module output
  name        = "${var.name_prefix}-cache"
  description = "Valkey (Redis protocol) from the EKS nodes only"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-cache"
  }
}

resource "aws_vpc_security_group_ingress_rule" "cache_from_nodes" {
  security_group_id            = aws_security_group.cache.id
  description                  = "Valkey from the Kong data planes on EKS"
  referenced_security_group_id = var.eks_cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
}
