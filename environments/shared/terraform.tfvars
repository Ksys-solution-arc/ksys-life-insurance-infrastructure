aws_region = "us-east-1"

# One image repository per service (ksys-life/<name>); add a line for a new service
repositories = [
  "customer-service",
  "policy-service",
  "premium-service",
  "payment-service",
  "claims-service",
  "notification-service",
  "frontend", # portal pages image (NGINX + static files)
]

# If dev or prod later run in their own AWS account, list those accounts so they can pull:
# pull_account_ids = ["222233334444"]

github_org      = "Ksys-solution-arc"
github_app_repo = "ksys-Life-insurance-app-code"
