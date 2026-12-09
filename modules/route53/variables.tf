variable "domain_name" {
  description = "Zone name, such as ksyslife.example.com"
  type        = string
}

variable "create_zone" {
  description = "Create the public hosted zone (then delegate it from the registrar) or look up an existing one"
  type        = bool
  default     = true
}

variable "alias_records" {
  description = "Alias records: key => record name, target DNS name and zone, and whether to add AAAA"
  type = map(object({
    name            = string
    target_dns_name = string
    target_zone_id  = string
    ipv6            = optional(bool, false)
  }))
  default = {}
}
