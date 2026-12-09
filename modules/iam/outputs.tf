output "eks_cluster_role_arn" {
  description = "EKS control plane role"
  value       = aws_iam_role.eks_cluster.arn
}

output "eks_node_role_arn" {
  description = "EKS worker node role"
  value       = aws_iam_role.eks_node.arn
}

output "ebs_csi_role_arn" {
  description = "EBS CSI driver role (Pod Identity)"
  value       = aws_iam_role.ebs_csi.arn
}

output "app_role_arn" {
  description = "KSYS application pods role (Pod Identity: ksys/ksys-app)"
  value       = aws_iam_role.app.arn
}

output "db_migrate_role_arn" {
  description = "DB init/migration job role (Pod Identity: ksys/ksys-db-migrate)"
  value       = aws_iam_role.db_migrate.arn
}

output "rds_monitoring_role_arn" {
  description = "RDS Enhanced Monitoring role"
  value       = aws_iam_role.rds_monitoring.arn
}

output "vpc_flow_logs_role_arn" {
  description = "VPC Flow Logs role"
  value       = aws_iam_role.vpc_flow_logs.arn
}

output "github_ecr_push_role_arn" {
  description = "Set as the AWS_ROLE_ARN organization variable for the app CI (null when disabled)"
  value       = var.enable_github_ecr_push ? aws_iam_role.github_ecr_push[0].arn : null
}

output "lb_controller_role_arn" {
  description = "AWS Load Balancer Controller role (Pod Identity)"
  value       = aws_iam_role.lb_controller.arn
}

output "external_dns_role_arn" {
  description = "external-dns role (Pod Identity)"
  value       = aws_iam_role.external_dns.arn
}

output "external_secrets_role_arn" {
  description = "External Secrets Operator role (Pod Identity)"
  value       = aws_iam_role.external_secrets.arn
}

output "cluster_autoscaler_role_arn" {
  description = "Cluster Autoscaler role (Pod Identity)"
  value       = aws_iam_role.cluster_autoscaler.arn
}
