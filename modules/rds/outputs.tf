output "identifier" {
  description = "DB instance identifier"
  value       = aws_db_instance.this.identifier
}

output "address" {
  description = "Host name for the services' connection strings"
  value       = aws_db_instance.this.address
}

output "port" {
  description = "PostgreSQL port"
  value       = aws_db_instance.this.port
}

output "master_user_secret_arn" {
  description = "Secrets Manager secret holding the RDS-managed master password"
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}
