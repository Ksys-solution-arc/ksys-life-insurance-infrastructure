provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "ksys-life-insurance"
      Environment = "shared"
      ManagedBy   = "terraform"
      Repository  = "Ksys-solution-arc/ksys-life-insurance-infrastructure"
    }
  }
}
