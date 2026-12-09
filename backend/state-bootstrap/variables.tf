variable "aws_region" {
  description = "Region for the state buckets"
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Prefix for bucket and role names"
  type        = string
  default     = "ksys"
}

variable "environments" {
  description = "One state bucket and one plan/apply role pair per environment"
  type        = list(string)
  default     = ["dev", "prod"]
}

variable "github_org" {
  description = "GitHub organization that owns the infrastructure repository (case-sensitive)"
  type        = string
  default     = "Ksys-solution-arc"
}

variable "github_infra_repo" {
  description = "Infrastructure repository name (case-sensitive)"
  type        = string
  default     = "ksys-life-insurance-infrastructure"
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub OIDC identity provider. Set false if the AWS account already has one (only one is allowed per account)."
  type        = bool
  default     = true
}
