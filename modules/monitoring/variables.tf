variable "name_prefix" {
  description = "Prefix for names, such as ksys-prod"
  type        = string
}

variable "environment" {
  description = "Environment name (dev or prod)"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for the SNS topic and the application log group"
  type        = string
}

variable "alarm_email" {
  description = "E-mail address for alarm notifications (confirm the subscription e-mail); empty for none"
  type        = string
  default     = ""
}

variable "log_retention_days" {
  description = "Application log retention"
  type        = number
  default     = 30
}

variable "alb_arn_suffix" {
  description = "ALB ARN suffix"
  type        = string
}

variable "target_group_arn_suffix" {
  description = "Gateway target group ARN suffix"
  type        = string
}

variable "cache_replication_group_id" {
  description = "ElastiCache replication group ID (nodes are <id>-001, -002, ...)"
  type        = string
}

variable "cache_num_nodes" {
  description = "Number of ElastiCache nodes"
  type        = number
}

variable "db_instance_identifier" {
  description = "RDS instance identifier"
  type        = string
}
