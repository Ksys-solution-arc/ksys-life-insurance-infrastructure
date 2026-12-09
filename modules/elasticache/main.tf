# ElastiCache (Valkey) for Kong rate-limiting counters.
#
# Kong in Konnect hybrid mode cannot use the "cluster" rate-limiting policy (data planes have no
# database), so the data planes share counters through this Redis-compatible store with the
# rate-limiting plugin's "redis" policy.
#   - database subnets, reachable only from the EKS nodes (security-groups module)
#   - TLS in transit, AUTH token, KMS encryption at rest
#   - Multi-AZ with automatic failover when num_nodes > 1 (prod)
#   - slow log to CloudWatch
#   - connection details (host, port, password, tls) in Secrets Manager: ksys-<env>/kong/redis

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.9"
    }
  }
}

locals {
  id = "${var.name_prefix}-valkey"
}

resource "aws_elasticache_subnet_group" "this" {
  name        = local.id
  description = "Subnets for ${local.id}"
  subnet_ids  = var.subnet_ids
}

resource "aws_cloudwatch_log_group" "slow_log" {
  name              = "/aws/elasticache/${local.id}/slow-log"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.log_kms_key_arn
}

# Letters and digits only: valid for ElastiCache AUTH and safe in any Kong config.
resource "random_password" "auth" {
  length  = 64
  special = false
}

resource "aws_elasticache_replication_group" "this" {
  #checkov:skip=CKV2_AWS_50:Multi-AZ automatic failover is on whenever num_nodes > 1 (prod runs 2); dev runs one node to save cost
  replication_group_id = local.id
  description          = "Kong rate-limiting counters (${var.name_prefix})"
  engine               = "valkey"
  engine_version       = var.engine_version
  node_type            = var.node_type
  num_cache_clusters   = var.num_nodes
  port                 = 6379

  automatic_failover_enabled = var.num_nodes > 1
  multi_az_enabled           = var.num_nodes > 1

  subnet_group_name  = aws_elasticache_subnet_group.this.name
  security_group_ids = [var.security_group_id]

  at_rest_encryption_enabled = true
  kms_key_id                 = var.kms_key_arn
  transit_encryption_enabled = true
  auth_token                 = random_password.auth.result
  auth_token_update_strategy = "ROTATE"

  snapshot_retention_limit   = var.snapshot_retention_days
  snapshot_window            = "18:00-19:00"
  maintenance_window         = "sun:19:00-sun:20:00"
  auto_minor_version_upgrade = true
  apply_immediately          = false

  log_delivery_configuration {
    destination      = aws_cloudwatch_log_group.slow_log.name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "slow-log"
  }
}

resource "aws_secretsmanager_secret" "kong_redis" {
  #checkov:skip=CKV2_AWS_57:The AUTH token is rotated by Terraform (replace random_password.auth); no rotation Lambda
  name                    = "${var.name_prefix}/kong/redis"
  description             = "Kong rate-limiting Redis (Valkey) connection: host, port, password, tls"
  kms_key_id              = var.secret_kms_key_arn
  recovery_window_in_days = var.secret_recovery_window_days
}

resource "aws_secretsmanager_secret_version" "kong_redis" {
  secret_id = aws_secretsmanager_secret.kong_redis.id
  secret_string = jsonencode({
    host     = aws_elasticache_replication_group.this.primary_endpoint_address
    port     = 6379
    password = random_password.auth.result
    tls      = true
  })
}
