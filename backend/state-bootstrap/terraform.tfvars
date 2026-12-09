aws_region        = "us-east-1"
name_prefix       = "ksys"
environments      = ["dev", "prod"]
github_org        = "Ksys-solution-arc"
github_infra_repo = "ksys-life-insurance-infrastructure"

# Set false if this AWS account already has the token.actions.githubusercontent.com provider.
create_github_oidc_provider = true
