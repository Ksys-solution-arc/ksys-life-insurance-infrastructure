output "arn" {
  description = "ALB ARN"
  value       = aws_lb.this.arn
}

output "arn_suffix" {
  description = "ALB ARN suffix (CloudWatch dimension)"
  value       = aws_lb.this.arn_suffix
}

output "dns_name" {
  description = "ALB DNS name"
  value       = aws_lb.this.dns_name
}

output "zone_id" {
  description = "ALB hosted zone ID (for Route 53 aliases)"
  value       = aws_lb.this.zone_id
}

output "target_group_arn_suffix" {
  description = "Gateway target group ARN suffix (CloudWatch dimension)"
  value       = aws_lb_target_group.gateway.arn_suffix
}

output "target_group_name" {
  description = "Kong target group name (used by the TargetGroupBinding in the platform-addon repo)"
  value       = aws_lb_target_group.gateway.name
}

output "target_group_arn" {
  description = "Kong target group ARN"
  value       = aws_lb_target_group.gateway.arn
}
