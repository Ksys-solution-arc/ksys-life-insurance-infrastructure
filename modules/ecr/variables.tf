variable "prefix" {
  description = "Repository name prefix: repositories are <prefix>/<service>"
  type        = string
  default     = "ksys-life"
}

variable "repositories" {
  description = "Service names, one repository each"
  type        = list(string)
}

variable "kms_key_arn" {
  description = "KMS key for image encryption; null uses AES256. Cannot be changed after creation."
  type        = string
  default     = null
}

variable "keep_images" {
  description = "Number of newest images to keep per repository"
  type        = number
  default     = 30
}

variable "pull_account_ids" {
  description = "Other AWS account IDs allowed to pull (for example a separate dev account)"
  type        = list(string)
  default     = []
}

variable "enable_github_push" {
  description = "Create the role the app repository's CI uses to push images (needs the GitHub OIDC provider from backend/state-bootstrap)"
  type        = bool
  default     = false
}

variable "github_push_role_name" {
  description = "Name of the push role (the app CI docs expect ksys-github-ecr-push)"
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

variable "github_app_subject_prefix" {
  description = "OIDC subject start for the app repository when it uses immutable subjects (gh api repos/<org>/<repo>/actions/oidc/customization/sub --jq .sub_claim_prefix); null = repo:<org>/<repo>"
  type        = string
  default     = null
}
