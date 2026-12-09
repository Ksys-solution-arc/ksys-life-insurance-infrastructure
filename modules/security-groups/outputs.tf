output "alb_security_group_id" {
  description = "ALB security group"
  value       = aws_security_group.alb.id
}

output "cache_security_group_id" {
  description = "ElastiCache (Valkey) security group"
  value       = aws_security_group.cache.id
}

output "rds_security_group_id" {
  description = "RDS security group"
  value       = aws_security_group.rds.id
}
