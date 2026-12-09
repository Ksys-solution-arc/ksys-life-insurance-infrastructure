output "ecr_registry" {
  description = "Registry for ksys-life-insurance-app-gitops image.registry: <this>/ksys-life"
  value       = "${module.ecr.registry_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

output "ecr_repository_urls" {
  description = "Image repository per service"
  value       = module.ecr.repository_urls
}

output "github_ecr_push_role_arn" {
  description = "Set as the AWS_ROLE_ARN organization variable for the app CI"
  value       = module.ecr.github_push_role_arn
}
