variable "name_prefix" {
  description = "Prefix for names, such as ksys-prod"
  type        = string
}

variable "staff_host" {
  description = "Staff portal host name, such as staff.ksyslife.example.com"
  type        = string
}

variable "auth_host" {
  description = "Keycloak sign-in host name, such as auth.ksyslife.example.com; its staff realm gets the same IP allow-list as the staff portal"
  type        = string
}

variable "staff_allowed_cidrs" {
  description = "Office / VPN CIDRs allowed to open the staff portal; empty allows everyone"
  type        = list(string)
  default     = []
}

variable "rate_limit" {
  description = "Maximum requests per client IP in any 5-minute window"
  type        = number
  default     = 2000
}

variable "log_kms_key_arn" {
  description = "KMS key (in us-east-1) for the WAF log group; null for CloudWatch's default encryption"
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "WAF log retention (1 year: the request audit trail for both portals)"
  type        = number
  default     = 365
}
