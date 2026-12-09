output "state_buckets" {
  description = "State bucket per environment: pass as -backend-config=\"bucket=...\" and set as TF_STATE_BUCKET_<ENV>"
  value       = { for env, bucket in aws_s3_bucket.state : env => bucket.id }
}

output "terraform_plan_role_arns" {
  description = "Set as repository variables TF_PLAN_ROLE_ARN_DEV / TF_PLAN_ROLE_ARN_PROD"
  value       = { for env, role in aws_iam_role.plan : env => role.arn }
}

output "terraform_apply_role_arns" {
  description = "Set as repository variables TF_APPLY_ROLE_ARN_DEV / TF_APPLY_ROLE_ARN_PROD"
  value       = { for env, role in aws_iam_role.apply : env => role.arn }
}

output "github_oidc_provider_arn" {
  description = "GitHub OIDC provider, also used by the app repo's ECR push role"
  value       = local.oidc_arn
}
