variable "name_prefix" {
  description = "Prefix for security group names, such as ksys-prod"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "eks_cluster_security_group_id" {
  description = "Cluster security group EKS attaches to the control plane ENIs and managed nodes"
  type        = string
}

variable "gateway_port" {
  description = "Kong proxy container port (ALB traffic port)"
  type        = number
  default     = 8000
}

variable "gateway_health_check_port" {
  description = "Kong status container port (ALB health check port)"
  type        = number
  default     = 8100
}
