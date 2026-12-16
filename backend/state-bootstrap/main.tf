# One-time bootstrap, run by an AWS admin from a workstation:
#   - an S3 state bucket per environment (state-dev, state-prod), with native S3 locking
#   - the GitHub OIDC identity provider (one per AWS account)
#   - per environment, two roles for the Terraform CI workflow:
#       ksys-terraform-plan-<env>   read-only, assumed by pull requests
#       ksys-terraform-apply-<env>  admin, assumed only by the GitHub environment <env>

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  partition    = data.aws_partition.current.partition
  envs         = toset(var.environments)
  repo         = "${var.github_org}/${var.github_infra_repo}"
  sub_prefix   = coalesce(var.github_oidc_subject_prefix, "repo:${local.repo}")
  oidc_host    = "token.actions.githubusercontent.com"
  oidc_arn     = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn
  bucket_names = { for env in local.envs : env => "${var.name_prefix}-tfstate-${env}-${local.account_id}" }
}

# ---------------------------------------------------------------------------------------------
# State buckets
# ---------------------------------------------------------------------------------------------
resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_145:SSE-S3 on purpose: the plan role is denied kms:Decrypt
  #checkov:skip=CKV_AWS_18:Access is audited by CloudTrail; a separate log bucket would need bootstrapping too
  #checkov:skip=CKV_AWS_144:Versioned; cross-region replication of state is not needed
  #checkov:skip=CKV2_AWS_62:No process consumes S3 events
  for_each = local.envs
  bucket   = local.bucket_names[each.key]

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name        = local.bucket_names[each.key]
    Environment = each.key
  }
}

resource "aws_s3_bucket_ownership_controls" "state" {
  for_each = local.envs
  bucket   = aws_s3_bucket.state[each.key].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  for_each                = local.envs
  bucket                  = aws_s3_bucket.state[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "state" {
  for_each = local.envs
  bucket   = aws_s3_bucket.state[each.key].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  for_each = local.envs
  bucket   = aws_s3_bucket.state[each.key].id

  rule {
    # SSE-S3: the plan role is denied kms:Decrypt, so state must not depend on a KMS key.
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  for_each = local.envs
  bucket   = aws_s3_bucket.state[each.key].id

  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "state_bucket" {
  for_each = local.envs

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state[each.key].arn, "${aws_s3_bucket.state[each.key].arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  for_each   = local.envs
  bucket     = aws_s3_bucket.state[each.key].id
  policy     = data.aws_iam_policy_document.state_bucket[each.key].json
  depends_on = [aws_s3_bucket_public_access_block.state]
}

# ---------------------------------------------------------------------------------------------
# GitHub OIDC identity provider (shared with the app repo's ECR push role)
# ---------------------------------------------------------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_github_oidc_provider ? 1 : 0
  url            = "https://${local.oidc_host}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1
  url   = "https://${local.oidc_host}"
}

# ---------------------------------------------------------------------------------------------
# Terraform plan role: pull requests only, read-only, cannot read data or secrets
# ---------------------------------------------------------------------------------------------
data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["${local.sub_prefix}:pull_request"]
    }
  }
}

resource "aws_iam_role" "plan" {
  for_each             = local.envs
  name                 = "${var.name_prefix}-terraform-plan-${each.key}"
  description          = "GitHub Actions: terraform plan for ${each.key} on pull requests (read-only)"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_read_only" {
  for_each   = local.envs
  role       = aws_iam_role.plan[each.key].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "plan_state" {
  for_each = local.envs

  statement {
    sid       = "ReadState"
    actions   = ["s3:ListBucket", "s3:GetObject"]
    resources = [aws_s3_bucket.state[each.key].arn, "${aws_s3_bucket.state[each.key].arn}/*"]
  }

  # ReadOnlyAccess can read objects and secrets. A pull request can change the workflow, so the
  # plan role must not be able to read claims documents, database secrets or parameters.
  # Exception: the partner CA bucket, which holds only the public CA certificate that Terraform
  # uploads (aws_s3_object.partner_ca_bundle) and must read back during plan.
  statement {
    sid     = "DenyReadingObjectsOutsideState"
    effect  = "Deny"
    actions = ["s3:GetObject", "s3:GetObjectVersion"]
    not_resources = [
      "${aws_s3_bucket.state[each.key].arn}/*",
      "arn:${local.partition}:s3:::${var.name_prefix}-${each.key}-partner-ca-${local.account_id}/*",
    ]
  }

  statement {
    sid       = "DenyReadingSecrets"
    effect    = "Deny"
    actions   = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
    resources = ["*"]
  }

  # Terraform manages one secret value (the Kong rate-limit cache token, already in state) and
  # must read it back during plan. Every other secret, and KMS decryption, stays denied.
  statement {
    sid           = "DenyReadingOtherSecrets"
    effect        = "Deny"
    actions       = ["secretsmanager:GetSecretValue"]
    not_resources = ["arn:${local.partition}:secretsmanager:*:${local.account_id}:secret:${var.name_prefix}-${each.key}/kong/redis-*"]
  }

  statement {
    sid       = "DenyDecryptExceptViaSecretsManager"
    effect    = "Deny"
    actions   = ["kms:Decrypt"]
    resources = ["*"]
    condition {
      test     = "StringNotEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.aws_region}.amazonaws.com"]
    }
  }

  statement {
    sid       = "ReadKongRedisSecret"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = ["arn:${local.partition}:secretsmanager:*:${local.account_id}:secret:${var.name_prefix}-${each.key}/kong/redis-*"]
  }

  statement {
    sid       = "DecryptThroughSecretsManager"
    actions   = ["kms:Decrypt"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "plan_state" {
  for_each = local.envs
  name     = "terraform-state-read"
  role     = aws_iam_role.plan[each.key].id
  policy   = data.aws_iam_policy_document.plan_state[each.key].json
}

# ---------------------------------------------------------------------------------------------
# Terraform apply role: only jobs running in the GitHub environment <env> (main branch + approval)
# ---------------------------------------------------------------------------------------------
data "aws_iam_policy_document" "apply_trust" {
  for_each = local.envs

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["${local.sub_prefix}:environment:${each.key}"]
    }
  }
}

resource "aws_iam_role" "apply" {
  for_each             = local.envs
  name                 = "${var.name_prefix}-terraform-apply-${each.key}"
  description          = "GitHub Actions: terraform apply for ${each.key} (GitHub environment ${each.key} only)"
  assume_role_policy   = data.aws_iam_policy_document.apply_trust[each.key].json
  max_session_duration = 3600
}

# Terraform creates IAM roles, KMS keys, EKS and networking, so the apply role needs broad rights.
# Tighten later with a permissions boundary once the stack is stable.
resource "aws_iam_role_policy_attachment" "apply_admin" {
  for_each   = local.envs
  role       = aws_iam_role.apply[each.key].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"
}
