environment = "prod"
aws_region  = "us-east-1"

# ---- DNS: replace with your real domain --------------------------------------------------------
# Customer portal: https://ksyslife.example.com   Staff portal: https://staff.ksyslife.example.com
domain_name     = "ksyslife.example.com"
create_dns_zone = true

# ---- Network -----------------------------------------------------------------------------------
vpc_cidr           = "10.20.0.0/16"
az_count           = 3
single_nat_gateway = false

# ---- EKS ---------------------------------------------------------------------------------------
kubernetes_version = "1.37"

# Replace with your office / VPN public IP(s). 203.0.113.0/24 is a documentation range.
eks_public_access_cidrs = ["203.0.113.10/32"]

# Replace with the role you use for AWS console/CLI access (for example the AWS SSO admin role).
cluster_admin_arns = ["arn:aws:iam::111122223333:role/AWSReservedSSO_AdministratorAccess_EXAMPLE"]

node_instance_types = ["m6i.large"]
node_capacity_type  = "ON_DEMAND"
node_min_size       = 3
node_desired_size   = 3
node_max_size       = 9

# ---- Database ----------------------------------------------------------------------------------
db_instance_class        = "db.r6g.large"
db_allocated_storage     = 100
db_max_allocated_storage = 500
db_multi_az              = true
db_backup_retention_days = 14
db_deletion_protection   = true

# ---- Kong rate-limiting cache: primary + replica in two AZs ------------------------------------
cache_node_type = "cache.t4g.medium"
cache_num_nodes = 2

# ---- Registry: prod owns the image repositories and the app CI push role -----------------------
enable_ecr = true
# If dev runs in a different AWS account, allow it to pull:
# ecr_pull_account_ids = ["444455556666"]

# ---- Edge and monitoring -----------------------------------------------------------------------
# Restrict the staff portal to office / VPN networks:
staff_allowed_cidrs = ["203.0.113.0/24"]
waf_rate_limit      = 2000
log_retention_days  = 90
alarm_email         = "platform-alerts@example.com"
