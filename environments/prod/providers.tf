locals {
  default_tags = {
    Project     = "ksys-life-insurance"
    Environment = var.environment
    ManagedBy   = "terraform"
    Repository  = "Ksys-solution-arc/ksys-life-insurance-infrastructure"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.default_tags
  }
}

# CloudFront certificates and the CloudFront WAF must live in us-east-1. Today that is also the
# main region; the alias keeps them in us-east-1 if aws_region ever changes.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = local.default_tags
  }
}
