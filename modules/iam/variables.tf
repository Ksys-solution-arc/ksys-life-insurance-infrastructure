variable "name_prefix" {
  description = "Prefix for role names, such as ksys-prod"
  type        = string
}

variable "eks_kms_key_arn" {
  description = "KMS key the EKS control plane uses to encrypt Kubernetes secrets"
  type        = string
}

variable "app_secret_arns" {
  description = "Secrets the application pods may read (the app database password)"
  type        = list(string)
}

variable "db_master_secret_arn" {
  description = "RDS-managed master user secret, readable only by the db-migrate job"
  type        = string
}

variable "documents_bucket_arn" {
  description = "Claims documents bucket"
  type        = string
}

variable "app_kms_key_arns" {
  description = "KMS keys protecting the app secrets and documents"
  type        = list(string)
}

variable "cluster_name" {
  description = "EKS cluster name (Cluster Autoscaler may only scale node groups tagged for it)"
  type        = string
}

variable "route53_zone_arn" {
  description = "Hosted zone external-dns may change"
  type        = string
}

variable "enable_github_ecr_push" {
  description = "Create the role the app repository's CI uses to push images to ECR"
  type        = bool
  default     = false
}

variable "github_ecr_push_role_name" {
  description = "Name of the ECR push role (the app CI docs expect ksys-github-ecr-push)"
  type        = string
  default     = "ksys-github-ecr-push"
}

variable "github_org" {
  description = "GitHub organization of the app repository (case-sensitive)"
  type        = string
  default     = "Ksys-solution-arc"
}

variable "github_app_repo" {
  description = "App repository name (case-sensitive)"
  type        = string
  default     = "ksys-Life-insurance-app-code"
}

variable "github_branch" {
  description = "Only workflows on this branch may push images"
  type        = string
  default     = "main"
}

variable "ecr_repository_arns" {
  description = "ECR repositories the push role may write to"
  type        = list(string)
  default     = []
}
