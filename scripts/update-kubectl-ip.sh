#!/usr/bin/env bash
# Update the kubectl access IP of the dev EKS cluster (eks_public_access_cidrs)
# through the normal pull request flow:
#   check IP -> branch -> change tfvars -> PR -> wait for checks -> verify plan
#   -> merge (Yaathvik2020, bypass) or ask Yaathvik2020 to approve -> wait for apply.
#
# Usage:   ./update-kubectl-ip.sh
# Options: REPO_DIR=~/sudhan/ksys-life-insurance-infrastructure ./update-kubectl-ip.sh
set -euo pipefail

REPO="Ksys-solution-arc/ksys-life-insurance-infrastructure"
REPO_DIR="${REPO_DIR:-$HOME/ksys-life-insurance-infrastructure}"
TFVARS="environments/dev/terraform.tfvars"
REGION="us-east-1"
CLUSTER="ksys-dev-eks"
APPROVER="Yaathvik2020"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[31mSTOP: %s\033[0m\n' "$*" >&2; exit 1; }

cd "$REPO_DIR" || fail "Repository folder $REPO_DIR not found (set REPO_DIR=...)"
ME=$(gh api user --jq .login) || fail "gh is not logged in"
say "GitHub account: $ME   Repository folder: $REPO_DIR"

# 1. Compare the current public IP with what the cluster allows
MY_IP=$(curl -fsS https://ifconfig.me)
[[ $MY_IP =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || fail "Could not read your public IP (got: $MY_IP)"
CLUSTER_IPS=$(aws eks describe-cluster --region "$REGION" --name "$CLUSTER" \
  --query 'cluster.resourcesVpcConfig.publicAccessCidrs' --output text)
echo "Your public IP:  $MY_IP"
echo "Cluster allows:  $CLUSTER_IPS"
if grep -qw "$MY_IP/32" <<<"$CLUSTER_IPS"; then
  say "Your IP is already allowed. Nothing to do."
  exit 0
fi

# 2. Start from a clean, up-to-date main
[[ -z $(git status --porcelain --untracked-files=no) ]] || fail "Uncommitted changes in $REPO_DIR. Commit or stash them first."
git switch -q main
git pull -q --ff-only
if grep -q "\"$MY_IP/32\"" "$TFVARS"; then
  fail "main already contains $MY_IP but the cluster does not allow it yet.
Check the latest run on main: gh run list --repo $REPO --branch main --limit 1
If it failed, re-run it: gh run rerun <ID> --repo $REPO --failed"
fi

# 3. Branch and change only the one line
BRANCH="update-kubectl-ip-$(date +%Y%m%d-%H%M)"
git switch -q -c "$BRANCH"
sed -i "s|^eks_public_access_cidrs *=.*|eks_public_access_cidrs = [\"$MY_IP/32\"]|" "$TFVARS"
terraform fmt "$TFVARS" >/dev/null
[[ $(git diff --name-only) == "$TFVARS" ]] || fail "Unexpected changes: $(git diff --name-only)"
git --no-pager diff
git add "$TFVARS"
git commit -q -m "Update kubectl access IP to $MY_IP"
git push -q -u origin "$BRANCH"

# 4. Open the pull request
PR_URL=$(gh pr create --repo "$REPO" --base main --head "$BRANCH" \
  --title "Update kubectl access IP to $MY_IP" \
  --body "Public IP changed to $MY_IP. Expected plan: Plan dev 0 to add, 1 to change, 0 to destroy; Plan shared no changes.")
PR=${PR_URL##*/}
say "Pull request #$PR: $PR_URL"

# 5. Wait for the required checks
sleep 20
gh pr checks "$PR" --repo "$REPO" --required --watch --fail-fast \
  || fail "A check failed. Open $PR_URL and read the failed job."

# 6. Verify the plan touches only what we expect
RUN_ID=$(gh run list --repo "$REPO" --branch "$BRANCH" --limit 1 --json databaseId --jq '.[0].databaseId')
PLANS=$(gh run view "$RUN_ID" --repo "$REPO" --log | grep -E "Plan:|No changes" || true)
say "Plan summary:"
echo "$PLANS"
grep -q "Plan dev.*0 to add, 1 to change, 0 to destroy" <<<"$PLANS" \
  || fail "Plan dev is not '0 to add, 1 to change, 0 to destroy'. Review $PR_URL before merging."

# 7. Merge (approver) or hand over for approval (developer)
if [[ $ME == "$APPROVER" ]]; then
  read -rp "Checks green and plan as expected. Merge PR #$PR now (code-owner bypass)? [y/N] " ANSWER
  [[ $ANSWER == [yY] ]] || { say "Not merged. Merge later in the browser: $PR_URL"; exit 0; }
  gh pr merge "$PR" --repo "$REPO" --squash --delete-branch --admin
else
  gh pr edit "$PR" --repo "$REPO" --add-reviewer "$APPROVER" >/dev/null || true
  say "Ask $APPROVER to approve and merge: $PR_URL"
  exit 0
fi

# 8. Wait for the apply on main, then confirm
say "Waiting for the apply on main (about 5-10 minutes)..."
sleep 20
MAIN_RUN=$(gh run list --repo "$REPO" --branch main --limit 1 --json databaseId --jq '.[0].databaseId')
gh run watch "$MAIN_RUN" --repo "$REPO" --exit-status \
  || fail "The apply failed. Read it: gh run view $MAIN_RUN --repo $REPO --log-failed"
git switch -q main && git pull -q --ff-only
say "Cluster now allows: $(aws eks describe-cluster --region "$REGION" --name "$CLUSTER" \
  --query 'cluster.resourcesVpcConfig.publicAccessCidrs' --output text)"
aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER" >/dev/null
kubectl get nodes
