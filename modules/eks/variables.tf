variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version, such as 1.37. Pick one in EKS standard support."
  type        = string
}

variable "cluster_role_arn" {
  description = "IAM role for the EKS control plane"
  type        = string
}

variable "node_role_arn" {
  description = "IAM role for the worker nodes"
  type        = string
}

variable "ebs_csi_role_arn" {
  description = "IAM role for the EBS CSI driver (Pod Identity)"
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for the control plane ENIs and the nodes"
  type        = list(string)
}

variable "secrets_kms_key_arn" {
  description = "KMS key for Kubernetes secrets envelope encryption"
  type        = string
}

variable "log_kms_key_arn" {
  description = "KMS key for the control plane log group"
  type        = string
}

variable "log_retention_days" {
  description = "Control plane log retention"
  type        = number
  default     = 90
}

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API on the internet (restricted to public_access_cidrs)"
  type        = bool
  default     = true
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint (office / VPN egress IPs)"
  type        = list(string)
}

variable "admin_principal_arns" {
  description = "IAM roles or users given cluster-admin through EKS access entries"
  type        = list(string)

  validation {
    condition     = length(var.admin_principal_arns) > 0
    error_message = "Give at least one admin principal, otherwise nobody can use kubectl."
  }
}

variable "node_instance_types" {
  description = "Instance types for the node group"
  type        = list(string)
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_disk_size" {
  description = "Root volume size in GiB"
  type        = number
  default     = 50
}

variable "node_min_size" {
  description = "Minimum nodes"
  type        = number
}

variable "node_desired_size" {
  description = "Initial number of nodes"
  type        = number
}

variable "node_max_size" {
  description = "Maximum nodes"
  type        = number
}

variable "pod_identities" {
  description = "Pod Identity associations: key => namespace, service account and IAM role"
  type = map(object({
    namespace       = string
    service_account = string
    role_arn        = string
  }))
  default = {}
}
