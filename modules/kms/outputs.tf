output "key_arns" {
  description = "Key ARN per key name"
  value       = { for name, key in aws_kms_key.this : name => key.arn }
}

output "key_ids" {
  description = "Key ID per key name"
  value       = { for name, key in aws_kms_key.this : name => key.key_id }
}

output "aliases" {
  description = "Alias per key name"
  value       = { for name, alias in aws_kms_alias.this : name => alias.name }
}
