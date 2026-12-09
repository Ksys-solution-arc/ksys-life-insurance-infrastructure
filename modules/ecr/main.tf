# One ECR repository per service, named <prefix>/<service> (ksys-life/customer-service, ...).
# Matches the central CI: tags are MUTABLE because CI moves :latest, scan on push is on, and a
# lifecycle rule keeps the newest images. Other AWS accounts (for example a separate dev
# account) can be allowed to pull.

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

data "aws_partition" "current" {}

locals {
  repositories = toset(var.repositories)
}

resource "aws_ecr_repository" "this" {
  #checkov:skip=CKV_AWS_51:Tags are mutable on purpose: CI moves :latest; deployments should use the immutable :<short-sha> tag
  for_each             = local.repositories
  name                 = var.prefix == "" ? each.key : "${var.prefix}/${each.key}"
  image_tag_mutability = "MUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = var.kms_key_arn == null ? "AES256" : "KMS"
    kms_key         = var.kms_key_arn
  }
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = local.repositories
  repository = aws_ecr_repository.this[each.key].name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Remove untagged images after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the newest ${var.keep_images} images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.keep_images
        }
        action = { type = "expire" }
      },
    ]
  })
}

data "aws_iam_policy_document" "cross_account_pull" {
  count = length(var.pull_account_ids) > 0 ? 1 : 0

  statement {
    sid     = "CrossAccountPull"
    actions = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]

    principals {
      type        = "AWS"
      identifiers = [for id in var.pull_account_ids : "arn:${data.aws_partition.current.partition}:iam::${id}:root"]
    }
  }
}

resource "aws_ecr_repository_policy" "cross_account_pull" {
  for_each   = length(var.pull_account_ids) > 0 ? local.repositories : toset([])
  repository = aws_ecr_repository.this[each.key].name
  policy     = data.aws_iam_policy_document.cross_account_pull[0].json
}
