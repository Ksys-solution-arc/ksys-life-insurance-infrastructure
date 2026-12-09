variable "aws_region" {
  description = "Region of the image repositories (same as the environments)"
  type        = string
  default     = "us-east-1"
}

variable "repositories" {
  description = "One image repository per service, ksys-life/<name>"
  type        = list(string)
}

variable "pull_account_ids" {
  description = "Other AWS accounts allowed to pull images (when dev or prod run in their own account)"
  type        = list(string)
  default     = []
}

variable "github_org" {
  description = "GitHub organization of the app repository (case-sensitive)"
  type        = string
  default     = "Ksys-solution-arc"
}

variable "github_app_repo" {
  description = "App repository whose main branch may push images (case-sensitive)"
  type        = string
  default     = "ksys-Life-insurance-app-code"
}

variable "github_app_subject_prefix" {
  description = "OIDC subject start for the app repository if it uses immutable subjects; null = repo:<org>/<repo>"
  type        = string
  default     = null
}
