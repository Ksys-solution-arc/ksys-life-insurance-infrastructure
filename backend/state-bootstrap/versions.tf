terraform {
  required_version = "~> 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # Local state on purpose: this stack creates the remote state buckets.
  # Keep terraform.tfstate safe (or migrate it into the prod state bucket afterwards).
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project    = "ksys-life-insurance"
      Stack      = "state-bootstrap"
      ManagedBy  = "terraform"
      Repository = "${var.github_org}/${var.github_infra_repo}"
    }
  }
}
