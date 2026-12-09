variable "name_prefix" {
  description = "Prefix for resource names, such as ksys-prod"
  type        = string
}

variable "engine_version" {
  description = "PostgreSQL version (major, or major.minor); RDS picks the newest minor of a major"
  type        = string
  default     = "18"
}

variable "instance_class" {
  description = "Instance class, such as db.t4g.medium or db.r6g.large"
  type        = string
}

variable "allocated_storage" {
  description = "Initial storage in GiB"
  type        = number
  default     = 50
}

variable "max_allocated_storage" {
  description = "Storage autoscaling ceiling in GiB"
  type        = number
  default     = 200
}

variable "multi_az" {
  description = "Standby replica in a second AZ"
  type        = bool
  default     = false
}

variable "subnet_ids" {
  description = "Database subnets"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group that allows 5432 from the EKS nodes only"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for storage, Performance Insights and the master secret"
  type        = string
}

variable "master_username" {
  description = "Master user name (services use their own logins)"
  type        = string
  default     = "ksys_admin"
}

variable "backup_retention_days" {
  description = "Automated backup retention"
  type        = number
  default     = 7
}

variable "deletion_protection" {
  description = "Block deletion and take a final snapshot (prod)"
  type        = bool
  default     = true
}

variable "monitoring_role_arn" {
  description = "IAM role for Enhanced Monitoring"
  type        = string
}
