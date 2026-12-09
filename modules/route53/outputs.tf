output "zone_id" {
  description = "Hosted zone ID"
  value       = local.zone_id
}

output "name_servers" {
  description = "Name servers to set at the domain registrar (only when the zone is created here)"
  value       = var.create_zone ? aws_route53_zone.this[0].name_servers : []
}

output "zone_arn" {
  description = "Hosted zone ARN"
  value       = var.create_zone ? aws_route53_zone.this[0].arn : data.aws_route53_zone.existing[0].arn
}
