variable "domain_name" {
  description = "Primary name on the certificate"
  type        = string
}

variable "subject_alternative_names" {
  description = "Additional names on the certificate"
  type        = list(string)
  default     = []
}

variable "zone_id" {
  description = "Route 53 zone for the DNS validation records"
  type        = string
}
