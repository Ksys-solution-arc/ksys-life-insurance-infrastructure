variable "bucket_name" {
  description = "Globally unique bucket name"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for SSE-KMS; null uses SSE-S3 (AES256)"
  type        = string
  default     = null
}

variable "versioning" {
  description = "Keep previous object versions"
  type        = bool
  default     = true
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete a non-empty bucket (never for documents in prod)"
  type        = bool
  default     = false
}

variable "expire_after_days" {
  description = "Delete current objects after this many days (logs); null keeps them"
  type        = number
  default     = null
}

variable "noncurrent_version_expire_days" {
  description = "Delete previous versions after this many days"
  type        = number
  default     = 90
}

variable "allow_alb_access_logs" {
  description = "Let Elastic Load Balancing write access logs under alb/"
  type        = bool
  default     = false
}

variable "allow_s3_access_logs" {
  description = "Let S3 server access logging write under s3-access/"
  type        = bool
  default     = false
}

variable "access_log_bucket" {
  description = "Bucket that receives this bucket's server access logs; null for none"
  type        = string
  default     = null
}

variable "policy_documents" {
  description = "Extra bucket policy JSON documents to merge (for example CloudFront OAC read)"
  type        = list(string)
  default     = []
}

variable "enable_access_logs" {
  description = "Send server access logs to access_log_bucket. A plain true/false so Terraform knows the count at plan time, even before the log bucket exists."
  type        = bool
  default     = false
}
