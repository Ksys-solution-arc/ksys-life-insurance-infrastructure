# KSYS Life Insurance environment: wires the modules together.
# dev and prod use this same file; only terraform.tfvars and backend.hcl differ.
#
#   Internet -> Route 53 -> CloudFront (+ WAF) -> ALB -> Kong pods (ip target group)
#   gateway (deployed from the app's Kubernetes repo) serves both portals and routes /api/*
#   services -> RDS PostgreSQL, Secrets Manager, S3 documents        (IAM via EKS Pod Identity)
#   Kong data planes -> ElastiCache Valkey (shared rate-limiting counters)
#   EKS nodes pull images from ECR (environments/shared: repositories + the app CI push role)
#   cluster add-ons are installed from the separate add-on (platform) repository; the IAM roles
#   and Pod Identity links they use are created here

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  name_prefix  = "ksys-${var.environment}"
  cluster_name = "ksys-${var.environment}-eks"
  account_id   = data.aws_caller_identity.current.account_id
  region       = data.aws_region.current.region
  staff_host   = "staff.${var.domain_name}"
  auth_host    = "auth.${var.domain_name}" # Keycloak sign-in pages (keycloak repository)
  partner_host = "partners.${var.domain_name}"
  origin_host  = "origin.${var.domain_name}"
}

# Shared secret between CloudFront and the ALB (kept in Terraform state only).
resource "random_password" "origin_verify" {
  length  = 40
  special = false
}

# ---------------------------------------------------------------------------------------------
# Encryption keys
# ---------------------------------------------------------------------------------------------
module "kms" {
  source      = "../../modules/kms"
  name_prefix = local.name_prefix

  keys = {
    eks = { description = "EKS Kubernetes secrets envelope encryption" }
    rds = { description = "RDS, ElastiCache and their secrets" }
    s3  = { description = "Claims documents bucket" }
    logs = {
      description        = "CloudWatch Logs and alarm notifications"
      service_principals = ["logs.${local.region}.amazonaws.com", "cloudwatch.amazonaws.com"]
    }
  }
}

# ---------------------------------------------------------------------------------------------
# IAM roles (all of them)
# ---------------------------------------------------------------------------------------------
module "iam" {
  source      = "../../modules/iam"
  name_prefix = local.name_prefix

  eks_kms_key_arn      = module.kms.key_arns["eks"]
  app_secret_arns      = [aws_secretsmanager_secret.app_db_password.arn]
  db_master_secret_arn = module.rds.master_user_secret_arn
  documents_bucket_arn = module.documents_bucket.arn
  app_kms_key_arns     = [module.kms.key_arns["rds"], module.kms.key_arns["s3"]]

  cluster_name     = local.cluster_name
  route53_zone_arn = module.route53.zone_arn

  # Logs: names, not module outputs, so this module doesn't wait for the others
  application_log_group_name = "/ksys/${var.environment}/application"

  # Grafana may read only these: container logs (Fluent Bit), EKS control plane, RDS postgresql
  # and upgrade logs, Valkey slow log, WAF (request details of blocked calls), VPC flow logs.
  grafana_log_group_names = [
    "/ksys/${var.environment}/application",
    "/aws/eks/${local.cluster_name}/cluster",
    "/aws/rds/instance/${local.name_prefix}-postgres/*",
    "/aws/elasticache/${local.name_prefix}-valkey/slow-log",
    "aws-waf-logs-${local.name_prefix}",
    "/aws/vpc/${local.name_prefix}-flow-logs",
  ]
}

# ---------------------------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------------------------
module "vpc" {
  source      = "../../modules/vpc"
  name_prefix = local.name_prefix

  cidr                    = var.vpc_cidr
  az_count                = var.az_count
  single_nat_gateway      = var.single_nat_gateway
  flow_logs_role_arn      = module.iam.vpc_flow_logs_role_arn
  flow_logs_kms_key_arn   = module.kms.key_arns["logs"]
  flow_log_retention_days = var.log_retention_days
}

# ---------------------------------------------------------------------------------------------
# Kubernetes
# ---------------------------------------------------------------------------------------------
module "eks" {
  source = "../../modules/eks"

  cluster_name        = local.cluster_name
  kubernetes_version  = var.kubernetes_version
  cluster_role_arn    = module.iam.eks_cluster_role_arn
  node_role_arn       = module.iam.eks_node_role_arn
  ebs_csi_role_arn    = module.iam.ebs_csi_role_arn
  subnet_ids          = module.vpc.private_subnet_ids
  secrets_kms_key_arn = module.kms.key_arns["eks"]
  log_kms_key_arn     = module.kms.key_arns["logs"]
  log_retention_days  = var.log_retention_days

  endpoint_public_access = true
  public_access_cidrs    = var.eks_public_access_cidrs
  admin_principal_arns   = var.cluster_admin_arns

  node_instance_types = var.node_instance_types
  node_capacity_type  = var.node_capacity_type
  node_min_size       = var.node_min_size
  node_desired_size   = var.node_desired_size
  node_max_size       = var.node_max_size

  pod_identities = {
    app = {
      namespace       = "ksys"
      service_account = "ksys-app"
      role_arn        = module.iam.app_role_arn
    }
    db_migrate = {
      namespace       = "ksys"
      service_account = "ksys-db-migrate"
      role_arn        = module.iam.db_migrate_role_arn
    }
    # Keycloak's database setup Job (keycloak repository): same role, it only needs the RDS
    # master secret to create the keycloak database and login
    keycloak_db_init = {
      namespace       = "keycloak"
      service_account = "keycloak-db-init"
      role_arn        = module.iam.db_migrate_role_arn
    }
    # Cluster add-ons (installed from the add-on repository); its Helm values must use these
    # namespaces and service account names.
    aws_load_balancer_controller = {
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
      role_arn        = module.iam.lb_controller_role_arn
    }
    external_dns = {
      namespace       = "external-dns"
      service_account = "external-dns"
      role_arn        = module.iam.external_dns_role_arn
    }
    external_secrets = {
      namespace       = "external-secrets"
      service_account = "external-secrets"
      role_arn        = module.iam.external_secrets_role_arn
    }
    cluster_autoscaler = {
      namespace       = "kube-system"
      service_account = "cluster-autoscaler"
      role_arn        = module.iam.cluster_autoscaler_role_arn
    }
    # Observability (addons/observability, kube-prometheus-stack): traces to and from AWS X-Ray
    otel_collector = {
      namespace       = "observability"
      service_account = "otel-collector"
      role_arn        = module.iam.otel_collector_role_arn
    }
    grafana = {
      namespace       = "monitoring"
      service_account = "grafana"
      role_arn        = module.iam.grafana_role_arn
    }
    # Logs (addons/observability/fluent-bit): container logs to CloudWatch Logs
    fluent_bit = {
      namespace       = "observability"
      service_account = "fluent-bit"
      role_arn        = module.iam.fluent_bit_role_arn
    }
  }
}

module "security_groups" {
  source      = "../../modules/security-groups"
  name_prefix = local.name_prefix

  vpc_id                        = module.vpc.vpc_id
  eks_cluster_security_group_id = module.eks.cluster_security_group_id
  gateway_port                  = var.gateway_port
  gateway_health_check_port     = var.gateway_health_check_port
}

# ---------------------------------------------------------------------------------------------
# Database
# ---------------------------------------------------------------------------------------------
module "rds" {
  source      = "../../modules/rds"
  name_prefix = local.name_prefix

  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  multi_az              = var.db_multi_az
  backup_retention_days = var.db_backup_retention_days
  deletion_protection   = var.db_deletion_protection
  subnet_ids            = module.vpc.database_subnet_ids
  security_group_id     = module.security_groups.rds_security_group_id
  kms_key_arn           = module.kms.key_arns["rds"]
  monitoring_role_arn   = module.iam.rds_monitoring_role_arn
}

# The single DB_PASSWORD the six service logins share. Terraform creates the empty secret;
# the value is set once outside Terraform (see README) so it never lands in state.
resource "aws_secretsmanager_secret" "app_db_password" {
  #checkov:skip=CKV2_AWS_57:Shared by six service logins; rotate by hand (see README) until a rotation Lambda exists
  name                    = "${local.name_prefix}/app/db-password"
  description             = "Password of the six KSYS service database logins (letters and digits only)"
  kms_key_id              = module.kms.key_arns["rds"]
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

# Keycloak (keycloak repository). Created empty, values set once outside Terraform (keycloak
# README > Passwords) so they never land in state. External Secrets copies them into namespace
# keycloak (its role reads ${local.name_prefix}/*); the app pods cannot read them.
resource "aws_secretsmanager_secret" "keycloak_db_password" {
  #checkov:skip=CKV2_AWS_57:Rotate by hand (put a new value, then re-sync the keycloak Application) until a rotation Lambda exists
  name                    = "${local.name_prefix}/keycloak/db-password"
  description             = "Password of Keycloak's database login (letters and digits only)"
  kms_key_id              = module.kms.key_arns["rds"]
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

resource "aws_secretsmanager_secret" "keycloak_admin" {
  #checkov:skip=CKV2_AWS_57:Used only at Keycloak's first start (bootstrap administrator); not rotated
  name                    = "${local.name_prefix}/keycloak/admin"
  description             = "Keycloak bootstrap administrator and configuration service account (JSON)"
  kms_key_id              = module.kms.key_arns["rds"]
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

resource "aws_secretsmanager_secret" "keycloak_partner_clients" {
  #checkov:skip=CKV2_AWS_57:Rotate by hand (new value, re-sync keycloak, tell the partner) until a rotation Lambda exists
  name                    = "${local.name_prefix}/keycloak/partner-clients"
  description             = "Client secrets of the partners in Keycloak realm ksys-partners (JSON, PARTNER_<NAME>_SECRET)"
  kms_key_id              = module.kms.key_arns["rds"]
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

# ---------------------------------------------------------------------------------------------
# Kong rate-limiting cache: Konnect hybrid data planes share counters here ("redis" policy)
# ---------------------------------------------------------------------------------------------
module "elasticache" {
  source      = "../../modules/elasticache"
  name_prefix = local.name_prefix

  node_type                   = var.cache_node_type
  num_nodes                   = var.cache_num_nodes
  subnet_ids                  = module.vpc.database_subnet_ids
  security_group_id           = module.security_groups.cache_security_group_id
  kms_key_arn                 = module.kms.key_arns["rds"]
  secret_kms_key_arn          = module.kms.key_arns["rds"]
  secret_recovery_window_days = var.environment == "prod" ? 30 : 7
  log_kms_key_arn             = module.kms.key_arns["logs"]
  log_retention_days          = var.log_retention_days
}

# ---------------------------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------------------------
module "documents_bucket" {
  source        = "../../modules/s3"
  bucket_name   = "${local.name_prefix}-documents-${local.account_id}"
  kms_key_arn   = module.kms.key_arns["s3"]
  force_destroy = var.environment != "prod"

  # Who read or wrote which claim document: S3 server access logs in the logs bucket.
  enable_access_logs = true
  access_log_bucket  = module.logs_bucket.id
}

module "logs_bucket" {
  source                = "../../modules/s3"
  bucket_name           = "${local.name_prefix}-logs-${local.account_id}"
  allow_alb_access_logs = true
  allow_s3_access_logs  = true
  expire_after_days     = var.access_log_retention_days
  force_destroy         = true
}

# ---------------------------------------------------------------------------------------------
# DNS and certificates
# ---------------------------------------------------------------------------------------------
module "route53" {
  source      = "../../modules/route53"
  domain_name = var.domain_name
  create_zone = var.create_dns_zone

  alias_records = {
    customer = {
      name            = var.domain_name
      target_dns_name = module.cloudfront.domain_name
      target_zone_id  = module.cloudfront.hosted_zone_id
      ipv6            = true
    }
    staff = {
      name            = local.staff_host
      target_dns_name = module.cloudfront.domain_name
      target_zone_id  = module.cloudfront.hosted_zone_id
      ipv6            = true
    }
    auth = {
      name            = local.auth_host
      target_dns_name = module.cloudfront.domain_name
      target_zone_id  = module.cloudfront.hosted_zone_id
      ipv6            = true
    }
    origin = {
      name            = local.origin_host
      target_dns_name = module.alb.dns_name
      target_zone_id  = module.alb.zone_id
    }
  }
}

module "acm_alb" {
  source      = "../../modules/acm"
  domain_name = local.origin_host
  zone_id     = module.route53.zone_id
}

module "acm_cloudfront" {
  source = "../../modules/acm"

  providers = {
    aws = aws.us_east_1
  }

  domain_name               = var.domain_name
  subject_alternative_names = [local.staff_host, local.auth_host]
  zone_id                   = module.route53.zone_id
}

# ---------------------------------------------------------------------------------------------
# Edge: ALB, WAF, CloudFront
# ---------------------------------------------------------------------------------------------
module "alb" {
  source      = "../../modules/alb"
  name_prefix = local.name_prefix

  vpc_id               = module.vpc.vpc_id
  public_subnet_ids    = module.vpc.public_subnet_ids
  security_group_id    = module.security_groups.alb_security_group_id
  certificate_arn      = module.acm_alb.certificate_arn
  access_logs_bucket   = module.logs_bucket.id
  origin_verify_secret = random_password.origin_verify.result
  gateway_port         = var.gateway_port
  health_check_port    = var.gateway_health_check_port
  health_check_path    = var.gateway_health_check_path
  deletion_protection  = var.environment == "prod"
}

module "waf" {
  source = "../../modules/waf"

  providers = {
    aws = aws.us_east_1
  }

  name_prefix         = local.name_prefix
  staff_host          = local.staff_host
  auth_host           = local.auth_host
  staff_allowed_cidrs = var.staff_allowed_cidrs
  rate_limit          = var.waf_rate_limit

  # The logs KMS key lives in aws_region; WAF logs must be in us-east-1.
  log_kms_key_arn = var.aws_region == "us-east-1" ? module.kms.key_arns["logs"] : null
}

module "cloudfront" {
  source      = "../../modules/cloudfront"
  name_prefix = local.name_prefix

  aliases              = [var.domain_name, local.staff_host, local.auth_host]
  acm_certificate_arn  = module.acm_cloudfront.certificate_arn
  web_acl_arn          = module.waf.web_acl_arn
  origin_domain        = local.origin_host
  origin_verify_secret = random_password.origin_verify.result
  price_class          = var.cloudfront_price_class
}

# ---------------------------------------------------------------------------------------------
# Partner API: https://partners.<domain> on its own CloudFront distribution with viewer mTLS
#   partner (client certificate) -> CloudFront: certificate signed by the partner CA? not expired?
#     (no certificate or another CA: the TLS handshake fails, nothing reaches the ALB)
#   -> same WAF, ALB and Kong as the portals; Kong maps the certificate fingerprint to a partner
#      and checks its API key or OAuth2 token (platform-addon repository, konnect/)
# The portals' distribution has no mTLS, so browsers never need a certificate.
#
# Off until enable_partner_access = true. The CA certificate (public, no key) is committed as
# partner-ca/ca-bundle.pem by scripts/partner-pki.sh; the CA private key never leaves the
# administrator's ~/secure folder.
# ---------------------------------------------------------------------------------------------
module "partner_ca_bucket" {
  count  = var.enable_partner_access ? 1 : 0
  source = "../../modules/s3"

  bucket_name   = "${local.name_prefix}-partner-ca-${local.account_id}"
  force_destroy = var.environment != "prod"
}

resource "aws_s3_object" "partner_ca_bundle" {
  #checkov:skip=CKV_AWS_186:Public CA certificate (no secret); the bucket encrypts with SSE-S3
  count = var.enable_partner_access ? 1 : 0

  bucket       = module.partner_ca_bucket[0].id
  key          = "ca-bundle.pem"
  source       = "${path.module}/partner-ca/ca-bundle.pem"
  etag         = try(filemd5("${path.module}/partner-ca/ca-bundle.pem"), null)
  content_type = "application/x-pem-file"

  # Upload only after the bucket's versioning is on (else the object gets version "null")
  depends_on = [module.partner_ca_bucket]
}

# Every CA in ca-bundle.pem is trusted. CloudFront reads the bundle once, when the trust store
# is created (current object version); after a CA change, replace the trust store (runbook).
resource "aws_cloudfront_trust_store" "partners" {
  count = var.enable_partner_access ? 1 : 0

  name = "${local.name_prefix}-partner-ca"

  ca_certificates_bundle_source {
    ca_certificates_bundle_s3_location {
      bucket = module.partner_ca_bucket[0].id
      key    = aws_s3_object.partner_ca_bundle[0].key
      region = local.region
    }
  }
}

# Own certificate, so the portals' certificate is not replaced
module "acm_partners" {
  count  = var.enable_partner_access ? 1 : 0
  source = "../../modules/acm"

  providers = {
    aws = aws.us_east_1
  }

  domain_name = local.partner_host
  zone_id     = module.route53.zone_id
}

module "cloudfront_partners" {
  count       = var.enable_partner_access ? 1 : 0
  source      = "../../modules/cloudfront"
  name_prefix = "${local.name_prefix}-partners"

  aliases              = [local.partner_host]
  acm_certificate_arn  = module.acm_partners[0].certificate_arn
  web_acl_arn          = module.waf.web_acl_arn
  origin_domain        = local.origin_host
  origin_verify_secret = random_password.origin_verify.result
  price_class          = var.cloudfront_price_class
  viewer_function      = "partner-viewer"
  mtls_trust_store_id  = aws_cloudfront_trust_store.partners[0].id
}

resource "aws_route53_record" "partners" {
  for_each = var.enable_partner_access ? toset(["A", "AAAA"]) : toset([])

  zone_id = module.route53.zone_id
  name    = local.partner_host
  type    = each.key

  alias {
    name                   = module.cloudfront_partners[0].domain_name
    zone_id                = module.cloudfront_partners[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# ---------------------------------------------------------------------------------------------
# Monitoring
# ---------------------------------------------------------------------------------------------
module "monitoring" {
  source      = "../../modules/monitoring"
  name_prefix = local.name_prefix
  environment = var.environment

  kms_key_arn             = module.kms.key_arns["logs"]
  alarm_email             = var.alarm_email
  log_retention_days      = var.log_retention_days
  alb_arn_suffix          = module.alb.arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
  db_instance_identifier  = module.rds.identifier

  cache_replication_group_id = module.elasticache.replication_group_id
  cache_num_nodes            = var.cache_num_nodes
}
