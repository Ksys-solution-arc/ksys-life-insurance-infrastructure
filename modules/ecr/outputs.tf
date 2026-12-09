output "repository_urls" {
  description = "Repository URL per service"
  value       = { for name, repo in aws_ecr_repository.this : name => repo.repository_url }
}

output "repository_arns" {
  description = "Repository ARNs (for the ECR push role)"
  value       = [for repo in aws_ecr_repository.this : repo.arn]
}

output "registry_id" {
  description = "Registry (account) ID"
  value       = one(distinct([for repo in aws_ecr_repository.this : repo.registry_id]))
}

output "github_push_role_arn" {
  description = "Role for the app CI (organization variable AWS_ROLE_ARN); null when not created"
  value       = var.enable_github_push ? aws_iam_role.github_ecr_push[0].arn : null
}
