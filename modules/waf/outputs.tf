output "web_acl_arn" {
  description = "Web ACL ARN for the CloudFront distribution"
  value       = aws_wafv2_web_acl.this.arn
}

output "log_group_name" {
  description = "WAF request log group (us-east-1)"
  value       = aws_cloudwatch_log_group.waf.name
}
