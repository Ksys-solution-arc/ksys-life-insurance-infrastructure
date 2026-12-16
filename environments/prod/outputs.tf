output "portals" {
  description = "Public URLs"
  value = {
    customer = "https://${var.domain_name}"
    staff    = "https://${local.staff_host}"
    sign_in  = "https://${local.auth_host}"
    api      = "https://${var.domain_name}/api/"
  }
}

output "dns_name_servers" {
  description = "Delegate the domain to these name servers at your registrar (new zone only)"
  value       = module.route53.name_servers
}

output "eks_cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "kubeconfig_command" {
  description = "Configure kubectl"
  value       = "aws eks update-kubeconfig --region ${local.region} --name ${module.eks.cluster_name}"
}

output "rds_address" {
  description = "PostgreSQL host for the services"
  value       = module.rds.address
}

output "rds_master_secret_arn" {
  description = "RDS-managed master password (used by the db-migrate job)"
  value       = module.rds.master_user_secret_arn
}

output "app_db_password_secret_arn" {
  description = "Secret holding the services' shared DB_PASSWORD (set its value once, see README)"
  value       = aws_secretsmanager_secret.app_db_password.arn
}

output "kong_redis_endpoint" {
  description = "Valkey host for Kong's rate-limiting redis policy (port 6379, TLS on)"
  value       = module.elasticache.primary_endpoint
}

output "kong_redis_secret_arn" {
  description = "Secret with host, port, password, tls (for external-secrets / the Kong data plane)"
  value       = module.elasticache.secret_arn
}

output "documents_bucket" {
  description = "Claims documents bucket"
  value       = module.documents_bucket.id
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution in front of the ALB"
  value       = module.cloudfront.distribution_id
}

output "iam_roles" {
  description = "IAM roles created for this environment"
  value = {
    eks_cluster    = module.iam.eks_cluster_role_arn
    eks_node       = module.iam.eks_node_role_arn
    ebs_csi        = module.iam.ebs_csi_role_arn
    app            = module.iam.app_role_arn
    db_migrate     = module.iam.db_migrate_role_arn
    rds_monitoring = module.iam.rds_monitoring_role_arn
    vpc_flow_logs  = module.iam.vpc_flow_logs_role_arn
    lb_controller  = module.iam.lb_controller_role_arn
    external_dns   = module.iam.external_dns_role_arn
    ext_secrets    = module.iam.external_secrets_role_arn
    autoscaler     = module.iam.cluster_autoscaler_role_arn
  }
}

output "nat_public_ips" {
  description = "Outbound IPs (for allow-lists at payment or SMS providers)"
  value       = module.vpc.nat_public_ips
}

output "alarm_topic_arn" {
  description = "SNS topic receiving alarms"
  value       = module.monitoring.alarm_topic_arn
}

output "kong_target_group_name" {
  description = "ALB target group the Kong pods are registered in (TargetGroupBinding in the platform-addon repo)"
  value       = module.alb.target_group_name
}

output "partner_api" {
  description = "Partner API address and its CloudFront distribution (null while enable_partner_access is off)"
  value = var.enable_partner_access ? {
    url             = "https://${local.partner_host}/partner/v1/"
    distribution_id = module.cloudfront_partners[0].distribution_id
    trust_store_id  = aws_cloudfront_trust_store.partners[0].id
  } : null
}
