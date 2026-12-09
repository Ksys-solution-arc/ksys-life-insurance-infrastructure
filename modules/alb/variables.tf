variable "name_prefix" {
  description = "Prefix for names (ALB names are limited to 32 characters)"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the ALB"
  type        = list(string)
}

variable "security_group_id" {
  description = "ALB security group (CloudFront prefix list only)"
  type        = string
}

variable "certificate_arn" {
  description = "ACM certificate for origin.<domain> in the ALB's region"
  type        = string
}

variable "access_logs_bucket" {
  description = "Bucket for ALB access logs"
  type        = string
}

variable "origin_verify_secret" {
  description = "Value of the X-Origin-Verify header CloudFront sends"
  type        = string
  sensitive   = true
}

variable "gateway_port" {
  description = "Kong proxy container port (traffic port on each Kong pod IP)"
  type        = number
  default     = 8000
}

variable "health_check_port" {
  description = "Kong status port on each Kong pod IP"
  type        = number
  default     = 8100
}

variable "health_check_path" {
  description = "Kong readiness endpoint (200 once the pod has its configuration from Konnect)"
  type        = string
  default     = "/status/ready"
}

variable "deletion_protection" {
  description = "Block ALB deletion"
  type        = bool
  default     = false
}
