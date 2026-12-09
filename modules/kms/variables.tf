variable "name_prefix" {
  description = "Prefix for key aliases, such as ksys-prod"
  type        = string
}

variable "keys" {
  description = "Keys to create: name => description and AWS service principals allowed to use the key"
  type = map(object({
    description        = string
    service_principals = optional(list(string), [])
  }))
}

variable "deletion_window_in_days" {
  description = "Waiting period before a scheduled key deletion"
  type        = number
  default     = 30
}
