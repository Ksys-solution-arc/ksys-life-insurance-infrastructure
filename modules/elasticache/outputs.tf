output "replication_group_id" {
  description = "Replication group ID (CloudWatch dimension prefix)"
  value       = aws_elasticache_replication_group.this.id
}

output "primary_endpoint" {
  description = "Host Kong uses for the rate-limiting redis policy (TLS, port 6379)"
  value       = aws_elasticache_replication_group.this.primary_endpoint_address
}

output "member_cluster_ids" {
  description = "Node IDs (CacheClusterId dimension)"
  value       = aws_elasticache_replication_group.this.member_clusters
}

output "secret_arn" {
  description = "Secrets Manager secret with host, port, password and tls"
  value       = aws_secretsmanager_secret.kong_redis.arn
}
