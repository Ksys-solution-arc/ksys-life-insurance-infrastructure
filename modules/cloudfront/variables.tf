variable "name_prefix" {
  description = "Prefix for names, such as ksys-prod"
  type        = string
}

variable "aliases" {
  description = "Host names served: the customer domain, staff.<domain> and auth.<domain> (Keycloak)"
  type        = list(string)
}

variable "acm_certificate_arn" {
  description = "Certificate in us-east-1 covering all aliases"
  type        = string
}

variable "web_acl_arn" {
  description = "WAF web ACL (scope CLOUDFRONT)"
  type        = string
}

variable "origin_domain" {
  description = "Host name of the ALB origin, such as origin.<domain>"
  type        = string
}

variable "origin_verify_secret" {
  description = "Secret header value the ALB requires"
  type        = string
  sensitive   = true
}

variable "price_class" {
  description = "PriceClass_200 includes India; PriceClass_All adds South America and Oceania"
  type        = string
  default     = "PriceClass_200"
}
