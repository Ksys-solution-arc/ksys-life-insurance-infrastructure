# ---- General -----------------------------------------------------------------------------------
variable "environment" {
  description = "dev or prod"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "aws_region" {
  description = "Main region"
  type        = string
  default     = "us-east-1"
}

variable "log_retention_days" {
  description = "Retention for CloudWatch log groups (flow logs, EKS, WAF, application)"
  type        = number
  default     = 90
}

variable "access_log_retention_days" {
  description = "Retention for ALB access logs in S3"
  type        = number
  default     = 90
}

# ---- DNS ---------------------------------------------------------------------------------------
variable "domain_name" {
  description = "Customer portal domain; the staff portal is staff.<domain> and the ALB origin.<domain>"
  type        = string
}

variable "create_dns_zone" {
  description = "Create the Route 53 public zone (true) or use an existing one (false)"
  type        = bool
  default     = true
}

# ---- Network -----------------------------------------------------------------------------------
variable "vpc_cidr" {
  description = "VPC CIDR (/16); use a different one per environment"
  type        = string
}

variable "az_count" {
  description = "Availability Zones to use"
  type        = number
  default     = 3
}

variable "single_nat_gateway" {
  description = "One shared NAT gateway (dev) instead of one per AZ (prod)"
  type        = bool
  default     = false
}

# ---- EKS ---------------------------------------------------------------------------------------
variable "kubernetes_version" {
  description = "EKS Kubernetes version (choose one in standard support)"
  type        = string
  default     = "1.37"
}

variable "eks_public_access_cidrs" {
  description = "Networks allowed to reach the Kubernetes API (office / VPN egress IPs)"
  type        = list(string)
}

variable "cluster_admin_arns" {
  description = "IAM roles/users that get cluster-admin (for example your AWS SSO admin role)"
  type        = list(string)
}

variable "node_instance_types" {
  description = "Worker node instance types"
  type        = list(string)
  default     = ["m6i.large"]
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
}

variable "node_min_size" {
  description = "Minimum worker nodes"
  type        = number
  default     = 2
}

variable "node_desired_size" {
  description = "Initial worker nodes"
  type        = number
  default     = 3
}

variable "node_max_size" {
  description = "Maximum worker nodes"
  type        = number
  default     = 6
}

variable "gateway_port" {
  description = "Kong proxy container port (ALB sends traffic to each Kong pod IP on this port)"
  type        = number
  default     = 8000
}

variable "gateway_health_check_port" {
  description = "Kong status container port (ALB health check)"
  type        = number
  default     = 8100
}

variable "gateway_health_check_path" {
  description = "Kong readiness endpoint used by the ALB health check"
  type        = string
  default     = "/status/ready"
}

# ---- Database ----------------------------------------------------------------------------------
variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
}

variable "db_allocated_storage" {
  description = "Initial storage (GiB)"
  type        = number
  default     = 50
}

variable "db_max_allocated_storage" {
  description = "Storage autoscaling limit (GiB)"
  type        = number
  default     = 200
}

variable "db_multi_az" {
  description = "Multi-AZ standby"
  type        = bool
  default     = false
}

variable "db_backup_retention_days" {
  description = "Automated backup retention"
  type        = number
  default     = 7
}

variable "db_deletion_protection" {
  description = "Deletion protection and final snapshot"
  type        = bool
  default     = true
}

# ---- Kong rate-limiting cache (ElastiCache Valkey) ---------------------------------------------
variable "cache_node_type" {
  description = "ElastiCache node type"
  type        = string
  default     = "cache.t4g.micro"
}

variable "cache_num_nodes" {
  description = "1 = single node (dev); 2+ = Multi-AZ with automatic failover (prod)"
  type        = number
  default     = 1
}

# ---- Container registry and CI -----------------------------------------------------------------
variable "enable_ecr" {
  description = "Create the ECR repositories and the GitHub ECR push role in this environment (prod)"
  type        = bool
  default     = false
}

variable "ecr_pull_account_ids" {
  description = "Other AWS accounts allowed to pull images (if dev runs in a separate account)"
  type        = list(string)
  default     = []
}

variable "github_org" {
  description = "GitHub organization of the app repository"
  type        = string
  default     = "Ksys-solution-arc"
}

variable "github_app_repo" {
  description = "App repository whose main branch may push images"
  type        = string
  default     = "ksys-Life-insurance-app-code"
}

# ---- Edge --------------------------------------------------------------------------------------
variable "staff_allowed_cidrs" {
  description = "Networks allowed to open the staff portal (WAF); empty allows everyone"
  type        = list(string)
  default     = []
}

variable "waf_rate_limit" {
  description = "Requests per client IP per 5 minutes before WAF blocks"
  type        = number
  default     = 2000
}

variable "cloudfront_price_class" {
  description = "CloudFront price class (PriceClass_200 includes India)"
  type        = string
  default     = "PriceClass_200"
}

# ---- Monitoring --------------------------------------------------------------------------------
variable "alarm_email" {
  description = "E-mail for alarm notifications; empty for none"
  type        = string
  default     = ""
}
