output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "VPC CIDR"
  value       = aws_vpc.this.cidr_block
}

output "azs" {
  description = "Availability Zones in use"
  value       = local.azs
}

output "public_subnet_ids" {
  description = "Public subnets (ALB, NAT)"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnets (EKS nodes and pods)"
  value       = aws_subnet.private[*].id
}

output "database_subnet_ids" {
  description = "Database subnets (RDS)"
  value       = aws_subnet.database[*].id
}

output "nat_public_ips" {
  description = "Outbound IPs of the NAT gateways (for allow-lists at third parties)"
  value       = aws_eip.nat[*].public_ip
}
