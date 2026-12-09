output "cluster_name" {
  description = "EKS cluster name"
  value       = aws_eks_cluster.this.name
}

output "cluster_arn" {
  description = "EKS cluster ARN"
  value       = aws_eks_cluster.this.arn
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint"
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority" {
  description = "Base64 cluster CA certificate"
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "Security group EKS created for the control plane and managed nodes"
  value       = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}

output "node_group_asg_name" {
  description = "Auto Scaling group behind the managed node group (registered with the ALB target group)"
  value       = aws_eks_node_group.default.resources[0].autoscaling_groups[0].name
}

output "oidc_issuer_url" {
  description = "Cluster OIDC issuer (only needed for IRSA; this stack uses Pod Identity)"
  value       = aws_eks_cluster.this.identity[0].oidc[0].issuer
}
