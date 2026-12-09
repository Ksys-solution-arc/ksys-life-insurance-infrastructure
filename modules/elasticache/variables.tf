variable "name_prefix" {
  description = "Prefix for names, such as ksys-prod"
  type        = string
}

variable "engine_version" {
  description = "Valkey version"
  type        = string
  default     = "9.1"
}

variable "node_type" {
  description = "Node type, such as cache.t4g.micro (dev) or cache.t4g.medium (prod)"
  type        = string
}

variable "num_nodes" {
  description = "1 = single node; 2 or more = primary + replicas with Multi-AZ automatic failover"
  type        = number
  default     = 1

  validation {
    condition     = var.num_nodes >= 1 && var.num_nodes <= 6
    error_message = "num_nodes must be between 1 and 6."
  }
}

variable "subnet_ids" {
  description = "Subnets for the cache nodes (the database subnets)"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group that allows 6379 from the EKS nodes only"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for encryption at rest"
  type        = string
}

variable "secret_kms_key_arn" {
  description = "KMS key for the Secrets Manager secret"
  type        = string
}

variable "secret_recovery_window_days" {
  description = "Days a deleted secret can be restored"
  type        = number
  default     = 7
}

variable "log_kms_key_arn" {
  description = "KMS key for the slow-log group"
  type        = string
}

variable "log_retention_days" {
  description = "Slow-log retention"
  type        = number
  default     = 30
}

variable "snapshot_retention_days" {
  description = "Daily snapshots to keep (counters are short-lived; 1 is enough)"
  type        = number
  default     = 1
}
