variable "name_prefix" {
  description = "Prefix for resource names, such as ksys-prod"
  type        = string
}

variable "cidr" {
  description = "VPC CIDR, a /16 such as 10.20.0.0/16"
  type        = string
}

variable "az_count" {
  description = "Number of Availability Zones (2 or 3)"
  type        = number
  default     = 3

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "single_nat_gateway" {
  description = "One NAT gateway for all AZs (cheaper, for dev) instead of one per AZ"
  type        = bool
  default     = false
}

variable "flow_logs_role_arn" {
  description = "IAM role that VPC Flow Logs uses to write to CloudWatch Logs"
  type        = string
}

variable "flow_logs_kms_key_arn" {
  description = "KMS key for the flow log group"
  type        = string
}

variable "flow_log_retention_days" {
  description = "Flow log retention"
  type        = number
  default     = 90
}
