output "alarm_topic_arn" {
  description = "SNS topic for alarms"
  value       = aws_sns_topic.alarms.arn
}

output "application_log_group" {
  description = "Log group for the services' logs"
  value       = aws_cloudwatch_log_group.application.name
}

output "dashboard_name" {
  description = "CloudWatch dashboard"
  value       = aws_cloudwatch_dashboard.this.dashboard_name
}
