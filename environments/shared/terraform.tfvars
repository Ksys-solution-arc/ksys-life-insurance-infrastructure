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

# If the app repository uses immutable OIDC subjects, set its prefix (otherwise leave commented):
#   gh api repos/Ksys-solution-arc/ksys-Life-insurance-app-code/actions/oidc/customization/sub --jq .sub_claim_prefix
# github_app_subject_prefix = "repo:Ksys-solution-arc@366627928/ksys-Life-insurance-app-code@<repo id>"
