output "id" {
  description = "Bucket name (available once the bucket policy is in place)"
  value       = aws_s3_bucket.this.id
  depends_on  = [aws_s3_bucket_policy.this]
}

output "arn" {
  description = "Bucket ARN"
  value       = aws_s3_bucket.this.arn
}

output "bucket_regional_domain_name" {
  description = "Regional domain name (CloudFront S3 origin)"
  value       = aws_s3_bucket.this.bucket_regional_domain_name
}
