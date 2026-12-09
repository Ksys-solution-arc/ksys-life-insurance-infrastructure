environment = "dev"
aws_region  = "us-east-1"

# ---- DNS: replace with your real domain --------------------------------------------------------
# Customer portal: https://dev.ksyslife.example.com   Staff portal: https://staff.dev.ksyslife.example.com
domain_name     = "dev.ksyslife.example.com"
create_dns_zone = true

# ---- Network -----------------------------------------------------------------------------------
vpc_cidr           = "10.10.0.0/16"
az_count           = 2
single_nat_gateway = true

# ---- EKS ---------------------------------------------------------------------------------------
kubernetes_version = "1.37"

# Replace with your office / VPN public IP(s). 203.0.113.0/24 is a documentation range.
eks_public_access_cidrs = ["203.0.113.10/32"]

# Replace with the role you use for AWS console/CLI access (for example the AWS SSO admin role).
cluster_admin_arns = ["arn:aws:iam::111122223333:role/AWSReservedSSO_AdministratorAccess_EXAMPLE"]

node_instance_types = ["t3.large", "t3a.large"]
node_capacity_type  = "SPOT"
node_min_size       = 1
node_desired_size   = 2
node_max_size       = 3

# ---- Database ----------------------------------------------------------------------------------
db_instance_class        = "db.t4g.medium"
db_allocated_storage     = 20
db_max_allocated_storage = 50
db_multi_az              = false
db_backup_retention_days = 3
db_deletion_protection   = false

# ---- Kong rate-limiting cache ------------------------------------------------------------------
cache_node_type = "cache.t4g.micro"
cache_num_nodes = 1

# ---- Registry: images live in the prod environment's ECR -----------------------------------------
enable_ecr = false

# ---- Edge and monitoring -----------------------------------------------------------------------
staff_allowed_cidrs = []
waf_rate_limit      = 2000
log_retention_days  = 30
alarm_email         = ""
