# Shared stack: what every environment uses and no single environment should own.
#   - ECR repositories ksys-life/<service>: the app CI pushes each image once; dev and prod
#     pull the same tested image (promotion = changing a tag in ksys-life-insurance-app-gitops)
#   - the GitHub OIDC role the app repository's CI pushes with (organization variable AWS_ROLE_ARN)
# Applied by Terraform CI before dev and prod. Exists on its own, so prod can be added later
# (or removed) without moving images.

module "ecr" {
  source = "../../modules/ecr"

  prefix           = "ksys-life"
  repositories     = var.repositories
  pull_account_ids = var.pull_account_ids

  enable_github_push = true
  github_org         = var.github_org
  github_app_repo    = var.github_app_repo

  github_app_subject_prefix = var.github_app_subject_prefix
}
