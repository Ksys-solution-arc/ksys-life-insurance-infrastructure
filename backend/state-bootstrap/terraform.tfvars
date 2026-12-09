# State bucket + CI roles per environment. "shared" holds the image repositories (ECR).
# Dev only for now; add "prod" to environments (and terraform apply again) when prod is built.
aws_region        = "us-east-1"
name_prefix       = "ksys"
environments      = ["shared", "dev"]
github_org        = "Ksys-solution-arc"
github_infra_repo = "ksys-life-insurance-infrastructure"

# Set false if this AWS account already has the token.actions.githubusercontent.com provider.
create_github_oidc_provider = true

# This repository uses immutable OIDC subjects (owner and repository IDs). From:
#   gh api repos/Ksys-solution-arc/ksys-life-insurance-infrastructure/actions/oidc/customization/sub
github_oidc_subject_prefix = "repo:Ksys-solution-arc@366627928/ksys-life-insurance-infrastructure@1489804851"
