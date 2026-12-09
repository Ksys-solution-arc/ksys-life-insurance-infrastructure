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
