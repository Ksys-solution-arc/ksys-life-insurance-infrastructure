# Every IAM role the platform needs, in one place, each with the narrowest trust and permissions
# that still lets it do its one job. See README "IAM roles" for who uses each role and why.
#
#   Role                         Assumed by                              Purpose
#   <prefix>-eks-cluster         EKS control plane                       Manage ENIs, encrypt Kubernetes secrets
#   <prefix>-eks-node            EC2 worker nodes                        Join the cluster, pull images, VPC CNI, SSM
#   <prefix>-ebs-csi             EBS CSI driver pod (Pod Identity)       Create and attach EBS volumes
#   <prefix>-app                 KSYS service pods (Pod Identity)        Read the app DB secret, claims documents
#   <prefix>-db-migrate          DB init/migration job (Pod Identity)    Read master + app DB secrets
#   <prefix>-rds-monitoring      RDS Enhanced Monitoring                 Publish OS metrics
#   <prefix>-vpc-flow-logs       VPC Flow Logs                           Write flow logs to CloudWatch
#   ksys-github-ecr-push         App repo CI on main (GitHub OIDC)       Push images to ECR (optional)
#   (add-on roles below are used by the add-on repository's Helm releases)
#   <prefix>-aws-lb-controller   kube-system/aws-load-balancer-controller  Manage extra AWS load balancers
#   <prefix>-external-dns        external-dns/external-dns               Route 53 records in this zone only
#   <prefix>-external-secrets    external-secrets/external-secrets       Read <prefix>/* secrets
#   <prefix>-cluster-autoscaler  kube-system/cluster-autoscaler          Scale this cluster's node groups

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  partition     = data.aws_partition.current.partition
  account_id    = data.aws_caller_identity.current.account_id
  region        = data.aws_region.current.region
  aws_policy    = "arn:${local.partition}:iam::aws:policy"
  flow_log_name = "/aws/vpc/${var.name_prefix}-flow-logs"
  log_group_arn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group"
}

# ---------------------------------------------------------------------------------------------
# Trust policies
# ---------------------------------------------------------------------------------------------
data "aws_iam_policy_document" "eks_cluster_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# EKS Pod Identity: the cluster's Pod Identity Agent assumes the role for one namespace +
# service account, set by aws_eks_pod_identity_association in the eks module.
data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

data "aws_iam_policy_document" "rds_monitoring_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["monitoring.rds.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "flow_logs_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

# ---------------------------------------------------------------------------------------------
# 1. EKS cluster role
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "eks_cluster" {
  name               = "${var.name_prefix}-eks-cluster"
  description        = "EKS control plane for ${var.name_prefix}"
  assume_role_policy = data.aws_iam_policy_document.eks_cluster_trust.json
}

resource "aws_iam_role_policy_attachment" "eks_cluster" {
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "${local.aws_policy}/AmazonEKSClusterPolicy"
}

data "aws_iam_policy_document" "eks_cluster_kms" {
  statement {
    sid       = "EnvelopeEncryptKubernetesSecrets"
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:DescribeKey", "kms:CreateGrant", "kms:ListGrants"]
    resources = [var.eks_kms_key_arn]
  }
}

resource "aws_iam_role_policy" "eks_cluster_kms" {
  name   = "kubernetes-secrets-encryption"
  role   = aws_iam_role.eks_cluster.id
  policy = data.aws_iam_policy_document.eks_cluster_kms.json
}

# ---------------------------------------------------------------------------------------------
# 2. EKS node role
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "eks_node" {
  name               = "${var.name_prefix}-eks-node"
  description        = "EKS managed node group instances for ${var.name_prefix}"
  assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
}

resource "aws_iam_role_policy_attachment" "eks_node" {
  for_each = toset([
    "AmazonEKSWorkerNodePolicy",          # join the cluster
    "AmazonEKS_CNI_Policy",               # VPC CNI assigns pod IPs (ENIs)
    "AmazonEC2ContainerRegistryPullOnly", # pull ksys-life/* images from ECR
    "AmazonSSMManagedInstanceCore",       # shell access through SSM, no SSH keys
  ])

  role       = aws_iam_role.eks_node.name
  policy_arn = "${local.aws_policy}/${each.key}"
}

# ---------------------------------------------------------------------------------------------
# 3. EBS CSI driver (Pod Identity)
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "ebs_csi" {
  name               = "${var.name_prefix}-ebs-csi"
  description        = "EBS CSI driver controller (kube-system/ebs-csi-controller-sa)"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "${local.aws_policy}/service-role/AmazonEBSCSIDriverPolicy"
}

# ---------------------------------------------------------------------------------------------
# 4. KSYS application pods (Pod Identity: ksys/ksys-app)
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "app" {
  name               = "${var.name_prefix}-app"
  description        = "KSYS Life services (namespace ksys, service account ksys-app)"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

data "aws_iam_policy_document" "app" {
  statement {
    sid       = "ReadAppDatabasePassword"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = var.app_secret_arns
  }

  statement {
    sid       = "ListClaimsDocuments"
    actions   = ["s3:ListBucket"]
    resources = [var.documents_bucket_arn]
  }

  statement {
    sid       = "ReadWriteClaimsDocuments"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${var.documents_bucket_arn}/*"]
  }

  statement {
    sid       = "UseDataKeys"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = var.app_kms_key_arns
  }
}

resource "aws_iam_role_policy" "app" {
  name   = "ksys-app"
  role   = aws_iam_role.app.id
  policy = data.aws_iam_policy_document.app.json
}

# ---------------------------------------------------------------------------------------------
# 5. Database init / migration job (Pod Identity: ksys/ksys-db-migrate)
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "db_migrate" {
  name               = "${var.name_prefix}-db-migrate"
  description        = "DB init and migrations (namespace ksys, service account ksys-db-migrate)"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

data "aws_iam_policy_document" "db_migrate" {
  statement {
    sid       = "ReadMasterAndAppDatabaseSecrets"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = concat(var.app_secret_arns, [var.db_master_secret_arn])
  }

  statement {
    sid       = "DecryptSecrets"
    actions   = ["kms:Decrypt"]
    resources = var.app_kms_key_arns
  }
}

resource "aws_iam_role_policy" "db_migrate" {
  name   = "ksys-db-migrate"
  role   = aws_iam_role.db_migrate.id
  policy = data.aws_iam_policy_document.db_migrate.json
}

# ---------------------------------------------------------------------------------------------
# 6. RDS Enhanced Monitoring
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "rds_monitoring" {
  name               = "${var.name_prefix}-rds-monitoring"
  description        = "RDS Enhanced Monitoring for ${var.name_prefix}"
  assume_role_policy = data.aws_iam_policy_document.rds_monitoring_trust.json
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "${local.aws_policy}/service-role/AmazonRDSEnhancedMonitoringRole"
}

# ---------------------------------------------------------------------------------------------
# 7. VPC Flow Logs
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "vpc_flow_logs" {
  name               = "${var.name_prefix}-vpc-flow-logs"
  description        = "VPC Flow Logs delivery to CloudWatch Logs"
  assume_role_policy = data.aws_iam_policy_document.flow_logs_trust.json
}

data "aws_iam_policy_document" "vpc_flow_logs" {
  statement {
    actions = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"]
    resources = [
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.flow_log_name}",
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.flow_log_name}:*",
    ]
  }
}

resource "aws_iam_role_policy" "vpc_flow_logs" {
  name   = "write-flow-logs"
  role   = aws_iam_role.vpc_flow_logs.id
  policy = data.aws_iam_policy_document.vpc_flow_logs.json
}

# ---------------------------------------------------------------------------------------------
# 9. AWS Load Balancer Controller (Pod Identity: kube-system/aws-load-balancer-controller)
#    Upstream policy for v3.7.1: policies/aws-load-balancer-controller.json
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "lb_controller" {
  name               = "${var.name_prefix}-aws-lb-controller"
  description        = "AWS Load Balancer Controller (kube-system/aws-load-balancer-controller)"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_policy" "lb_controller" {
  #checkov:skip=CKV_AWS_290:Upstream AWS Load Balancer Controller policy; write actions are limited by elbv2 and ec2 resource tag conditions
  #checkov:skip=CKV_AWS_355:Upstream AWS Load Balancer Controller policy; Describe and Create actions do not support resource-level scoping
  #checkov:skip=CKV_AWS_289:Upstream AWS Load Balancer Controller policy; permission changes are limited to resources tagged by the controller
  name        = "${var.name_prefix}-aws-lb-controller"
  description = "AWS Load Balancer Controller v3.7.1 (upstream iam_policy.json)"
  policy      = file("${path.module}/policies/aws-load-balancer-controller.json")
}

resource "aws_iam_role_policy_attachment" "lb_controller" {
  role       = aws_iam_role.lb_controller.name
  policy_arn = aws_iam_policy.lb_controller.arn
}

# ---------------------------------------------------------------------------------------------
# 10. external-dns (Pod Identity: external-dns/external-dns) - this hosted zone only
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "external_dns" {
  name               = "${var.name_prefix}-external-dns"
  description        = "external-dns (external-dns/external-dns): records in one hosted zone"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

data "aws_iam_policy_document" "external_dns" {
  statement {
    sid       = "ChangeRecordsInThisZone"
    actions   = ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets", "route53:ListTagsForResources"]
    resources = [var.route53_zone_arn]
  }

  statement {
    sid       = "TrackChanges"
    actions   = ["route53:GetChange"]
    resources = ["arn:${local.partition}:route53:::change/*"]
  }

  statement {
    sid       = "ListZones"
    actions   = ["route53:ListHostedZones"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "external_dns" {
  name   = "external-dns"
  role   = aws_iam_role.external_dns.id
  policy = data.aws_iam_policy_document.external_dns.json
}

# ---------------------------------------------------------------------------------------------
# 11. External Secrets (Pod Identity: external-secrets/external-secrets) - <prefix>/* only
#     The RDS master secret (rds!db-...) is outside this prefix, so only db-migrate reads it.
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "external_secrets" {
  name               = "${var.name_prefix}-external-secrets"
  description        = "External Secrets Operator (external-secrets/external-secrets): ${var.name_prefix}/* secrets"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

data "aws_iam_policy_document" "external_secrets" {
  statement {
    sid       = "ReadEnvironmentSecrets"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret", "secretsmanager:ListSecretVersionIds"]
    resources = ["arn:${local.partition}:secretsmanager:${local.region}:${local.account_id}:secret:${var.name_prefix}/*"]
  }

  statement {
    sid       = "DecryptThroughSecretsManager"
    actions   = ["kms:Decrypt"]
    resources = var.app_kms_key_arns

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${local.region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "external_secrets" {
  name   = "external-secrets"
  role   = aws_iam_role.external_secrets.id
  policy = data.aws_iam_policy_document.external_secrets.json
}

# ---------------------------------------------------------------------------------------------
# 12. Cluster Autoscaler (Pod Identity: kube-system/cluster-autoscaler) - this cluster's ASGs only
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "cluster_autoscaler" {
  name               = "${var.name_prefix}-cluster-autoscaler"
  description        = "Cluster Autoscaler (kube-system/cluster-autoscaler) for ${var.cluster_name}"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

data "aws_iam_policy_document" "cluster_autoscaler" {
  statement {
    sid = "Discover"
    actions = [
      "autoscaling:DescribeAutoScalingGroups",
      "autoscaling:DescribeAutoScalingInstances",
      "autoscaling:DescribeLaunchConfigurations",
      "autoscaling:DescribeScalingActivities",
      "autoscaling:DescribeTags",
      "ec2:DescribeImages",
      "ec2:DescribeInstanceTypes",
      "ec2:DescribeLaunchTemplateVersions",
      "ec2:GetInstanceTypesFromInstanceRequirements",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "DescribeThisClustersNodeGroups"
    actions   = ["eks:DescribeNodegroup"]
    resources = ["arn:${local.partition}:eks:${local.region}:${local.account_id}:nodegroup/${var.cluster_name}/*/*"]
  }

  statement {
    sid       = "ScaleOnlyThisClustersNodeGroups"
    actions   = ["autoscaling:SetDesiredCapacity", "autoscaling:TerminateInstanceInAutoScalingGroup"]
    resources = ["arn:${local.partition}:autoscaling:${local.region}:${local.account_id}:autoScalingGroup:*:autoScalingGroupName/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/k8s.io/cluster-autoscaler/${var.cluster_name}"
      values   = ["owned"]
    }
  }
}

resource "aws_iam_role_policy" "cluster_autoscaler" {
  name   = "cluster-autoscaler"
  role   = aws_iam_role.cluster_autoscaler.id
  policy = data.aws_iam_policy_document.cluster_autoscaler.json
}

# ---------------------------------------------------------------------------------------------
# 13. OpenTelemetry Collector (Pod Identity: observability/otel-collector) - write traces to X-Ray
#     Set up in the add-on repository (addons/observability). X-Ray write calls take no resource
#     ARN, so the AWS managed write-only policy is the narrowest option.
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "otel_collector" {
  name               = "${var.name_prefix}-otel-collector"
  description        = "OpenTelemetry Collector (observability/otel-collector): send traces to AWS X-Ray"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_role_policy_attachment" "otel_collector_xray_write" {
  role       = aws_iam_role.otel_collector.name
  policy_arn = "${local.aws_policy}/AWSXRayDaemonWriteAccess"
}

# ---------------------------------------------------------------------------------------------
# 14. Grafana (Pod Identity: monitoring/grafana) - read X-Ray traces, CloudWatch metrics and
#     only the log groups in var.grafana_log_group_names
#     kube-prometheus-stack in the add-on repository fixes the service account name to grafana.
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "grafana" {
  name               = "${var.name_prefix}-grafana"
  description        = "Grafana (monitoring/grafana): read X-Ray traces, CloudWatch metrics, listed log groups"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_role_policy_attachment" "grafana_xray_read" {
  role       = aws_iam_role.grafana.name
  policy_arn = "${local.aws_policy}/AWSXrayReadOnlyAccess"
}

# CloudWatch metrics only (RDS, ElastiCache, ALB, CloudFront, WAF, NAT ...).
# No CloudWatch Logs read: logs can hold request data, so Grafana does not get them.
# The AWS managed CloudWatchReadOnlyAccess is not used because it includes logs.
data "aws_iam_policy_document" "grafana_cloudwatch_read" {
  statement {
    sid = "ReadMetrics"

    # Only actions with no resource-level scoping, so "*" is the only possible resource.
    # Alarm and Contributor Insights reads are left out: the dashboards only graph metrics.
    actions = [
      "cloudwatch:ListMetrics",
      "cloudwatch:GetMetricData",
      "cloudwatch:DescribeAlarmsForMetric",
    ]

    resources = ["*"]
  }

  statement {
    sid       = "ResolveNamesAndTags"
    actions   = ["ec2:DescribeTags", "ec2:DescribeInstances", "ec2:DescribeRegions", "tag:GetResources"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "grafana_cloudwatch_read" {
  name   = "cloudwatch-metrics-read"
  role   = aws_iam_role.grafana.id
  policy = data.aws_iam_policy_document.grafana_cloudwatch_read.json
}

# Logs: list the log group names (the data source's picker) and query only the listed groups.
# No other log group can be read, even by name.
data "aws_iam_policy_document" "grafana_logs_read" {
  statement {
    sid       = "ListLogGroupNames"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"] # DescribeLogGroups has no resource type; it shows names only
  }

  statement {
    sid = "QueryListedLogGroups"

    actions = [
      "logs:DescribeLogStreams",
      "logs:GetLogGroupFields",
      "logs:GetLogEvents",
      "logs:FilterLogEvents",
      "logs:StartQuery",
      "logs:GetQueryResults",
    ]

    resources = flatten([for name in var.grafana_log_group_names : [
      "${local.log_group_arn}:${name}",
      "${local.log_group_arn}:${name}:*",
    ]])
  }

  statement {
    sid       = "StopOwnQueries"
    actions   = ["logs:StopQuery"]
    resources = ["*"] # StopQuery has no resource type
  }
}

resource "aws_iam_role_policy" "grafana_logs_read" {
  name   = "cloudwatch-logs-read"
  role   = aws_iam_role.grafana.id
  policy = data.aws_iam_policy_document.grafana_logs_read.json
}

# ---------------------------------------------------------------------------------------------
# 15. Fluent Bit (Pod Identity: observability/fluent-bit) - send container logs to one log group
#     The log group is created by Terraform (modules/monitoring: retention, KMS), so Fluent Bit
#     may only add streams and events to it, never create or delete groups.
# ---------------------------------------------------------------------------------------------
resource "aws_iam_role" "fluent_bit" {
  name               = "${var.name_prefix}-fluent-bit"
  description        = "Fluent Bit (observability/fluent-bit): write container logs to the application log group"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

data "aws_iam_policy_document" "fluent_bit" {
  statement {
    sid     = "WriteApplicationLogs"
    actions = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]

    resources = [
      "${local.log_group_arn}:${var.application_log_group_name}",
      "${local.log_group_arn}:${var.application_log_group_name}:*",
    ]
  }
}

resource "aws_iam_role_policy" "fluent_bit" {
  name   = "application-logs-write"
  role   = aws_iam_role.fluent_bit.id
  policy = data.aws_iam_policy_document.fluent_bit.json
}
