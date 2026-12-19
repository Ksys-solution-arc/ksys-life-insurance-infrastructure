variable "name_prefix" {
  description = "Prefix for role names, such as ksys-prod"
  type        = string
}

variable "eks_kms_key_arn" {
  description = "KMS key the EKS control plane uses to encrypt Kubernetes secrets"
  type        = string
}

variable "app_secret_arns" {
  description = "Secrets the application pods may read (the app database password)"
  type        = list(string)
}

variable "db_master_secret_arn" {
  description = "RDS-managed master user secret, readable only by the db-migrate job"
  type        = string
}

variable "documents_bucket_arn" {
  description = "Claims documents bucket"
  type        = string
}

variable "app_kms_key_arns" {
  description = "KMS keys protecting the app secrets and documents"
  type        = list(string)
}

variable "cluster_name" {
  description = "EKS cluster name (Cluster Autoscaler may only scale node groups tagged for it)"
  type        = string
}

variable "route53_zone_arn" {
  description = "Hosted zone external-dns may change"
  type        = string
}

variable "application_log_group_name" {
  description = "Log group Fluent Bit writes the cluster's container logs to (modules/monitoring)"
  type        = string
}

variable "grafana_log_group_names" {
  description = "Log groups Grafana may read and query; a name may end in /* for every group under it"
  type        = list(string)
}
