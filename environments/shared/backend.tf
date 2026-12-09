# Partial configuration: values come from backend.hcl, and the bucket (which contains the AWS
# account ID) is passed at init:
#   terraform init -backend-config=backend.hcl -backend-config="bucket=ksys-tfstate-shared-<account-id>"
terraform {
  backend "s3" {}
}
