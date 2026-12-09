# KSYS Life Insurance – Infrastructure

Terraform for the AWS platform that runs the KSYS Life services: network, EKS, PostgreSQL,
container registry, edge (CloudFront, WAF, ALB), DNS, certificates, encryption keys, IAM roles
and monitoring. Two environments, **dev** and **prod**, in **us-east-1 (N. Virginia)**.

## Architecture

```mermaid
flowchart LR
    user([Customers and staff]) --> r53[Route 53]
    r53 --> cf[CloudFront]
    waf[WAF<br/>us-east-1] -.protects.- cf
    cf -->|all paths + X-Origin-Verify| alb[ALB<br/>origin.domain]

    subgraph vpc[VPC 10.x.0.0/16 - 2 or 3 AZs]
        subgraph pub[Public subnets]
            alb
            nat[NAT gateway]
        end
        subgraph priv[Private subnets]
            eks[EKS managed nodes<br/>Kong pods - ALB ip targets<br/>portals + 6 services]
        end
        subgraph db[Database subnets - no internet]
            rds[(RDS PostgreSQL 18<br/>6 service databases)]
            valkey[(ElastiCache Valkey 9.1<br/>Kong rate-limit counters)]
        end
    end

    alb --> eks
    eks --> rds
    eks -->|Kong redis policy| valkey
    eks -->|Pod Identity| sm[Secrets Manager]
    eks -->|Pod Identity| s3d[(S3 claims documents)]
    eks --> nat
    ecr[(ECR ksys-life/*)] --> eks
    ci[App repo CI on main] -->|GitHub OIDC| ecr
    kms[KMS keys] -.encrypts.- rds
    kms -.encrypts.- s3d
    kms -.encrypts.- eks
    cw[CloudWatch alarms<br/>dashboard, logs] -.watches.- alb
    cw -.watches.- rds
```

Request path for everything, pages and API alike:
**Route 53 → CloudFront (+WAF) → ALB → Kong pods (directly, ip targets) → services → RDS**.
The ALB only accepts traffic from CloudFront (prefix-list security group + secret header).

This repository creates the AWS platform only. The application (gateway, six services, DB init
job) is deployed separately with Kubernetes manifests / Kustomize / Helm from its own repository;
see [What the Kubernetes manifests must use](#6-what-the-kubernetes-manifests-must-use).

## Versions

Latest stable releases on 2026-12-09. Dependabot (`.github/dependabot.yml`) opens weekly pull
requests for GitHub Actions and Terraform providers.

| Component | Version | Where it is set |
|---|---|---|
| Terraform | 1.17.3 (`~> 1.17`) | `TF_VERSION` in `terraform-ci.yml`, `versions.tf` |
| AWS provider | `~> 6.75` (6.75.0) | `versions.tf` |
| random provider | `~> 3.9` (3.9.1) | `versions.tf` |
| EKS Kubernetes | 1.37 (standard support until 1 Dec 2027) | `kubernetes_version` in `terraform.tfvars` |
| EKS node AMI | Amazon Linux 2023 | `modules/eks` |
| RDS PostgreSQL | 18 (newest minor picked by RDS) | `modules/rds` |
| ElastiCache Valkey | 9.1 | `modules/elasticache` |
| tflint / AWS ruleset | v0.66.0 / 0.50.0 | `terraform-ci.yml`, `.tflint.hcl` |
| Checkov | 3.4.14 on Python 3.13 | `terraform-ci.yml` |
| Actions | checkout v7, setup-terraform v4, setup-tflint v6, setup-python v7, configure-aws-credentials v6, codeql-action v4 | `terraform-ci.yml` |

## Layout

```
ksys-life-insurance-infrastructure/
├── modules/                 reusable building blocks (no provider config, no state)
│   ├── vpc/                 VPC, 3 subnet tiers, NAT, S3 endpoint, flow logs
│   ├── eks/                 cluster, access entries, add-ons, node group, Pod Identity
│   ├── ecr/                 ksys-life/<service> repositories
│   ├── rds/                 PostgreSQL, parameter group, managed master secret
│   ├── elasticache/         Valkey for Kong rate-limiting counters
│   ├── s3/                  private bucket with secure defaults (documents, logs)
│   ├── iam/                 every IAM role the platform needs
│   ├── kms/                 customer-managed keys
│   ├── security-groups/     ALB, node and RDS rules
│   ├── route53/             public zone and alias records
│   ├── acm/                 DNS-validated certificates
│   ├── alb/                 HTTPS load balancer, target group, node attachment
│   ├── cloudfront/          distribution in front of the ALB, viewer-host function
│   ├── waf/                 managed rules, rate limit, staff allow-list, logging
│   └── monitoring/          SNS, alarms, dashboard, application log group
├── environments/
│   ├── dev/                 same main.tf as prod; smaller sizes in terraform.tfvars
│   └── prod/
├── backend/
│   └── state-bootstrap/     state-dev and state-prod buckets, GitHub OIDC, Terraform CI roles
├── .github/workflows/
│   └── terraform-ci.yml     fmt, validate, tflint, Checkov, plan on PR, apply dev then prod
└── README.md
```

## AWS resources

| Module | Creates | Why |
|---|---|---|
| `kms` | Keys `eks`, `rds`, `s3`, `logs` with yearly rotation | Customer-managed encryption for Kubernetes secrets, database, documents, logs and alarms |
| `vpc` | VPC; public, private (/20) and database subnets per AZ; IGW; NAT (1 in dev, 1 per AZ in prod); S3 gateway endpoint; flow logs; default SG with no rules | Isolates each tier; database subnets have no internet route |
| `eks` | EKS cluster (secrets encrypted, all control-plane logs), access entries, add-ons `vpc-cni`, `kube-proxy`, `eks-pod-identity-agent`, `coredns`, `aws-ebs-csi-driver`, AL2023 managed node group, Pod Identity associations | Runs the six services; API mode access entries replace the aws-auth ConfigMap |
| `security-groups` | ALB SG (443 from CloudFront only), rules on the EKS cluster SG (Kong ports 8000/8100 from ALB), RDS SG (5432 from EKS only), cache SG (6379 from EKS only) | Only CloudFront → ALB → Kong → RDS / Valkey is open |
| `rds` | PostgreSQL 18, gp3, encrypted, TLS forced, Multi-AZ in prod, backups, Enhanced Monitoring, Performance Insights, RDS-managed master password | One server for `customer_db` … `notification_db`, as in local Compose |
| `elasticache` | Valkey 9.1 replication group (1 node in dev; primary + replica, Multi-AZ failover in prod), TLS + AUTH token, KMS at rest, slow log, secret `ksys-<env>/kong/redis` (host, port, password, tls) | Kong in Konnect hybrid mode has no database, so its data planes share rate-limit counters through the `redis` policy |
| `ecr` | `ksys-life/<service>` × 6 + `ksys-life/frontend` (portal pages), MUTABLE tags, scan on push, lifecycle (keep 30) | Images pushed by the app CI; created in **prod** only, dev pulls from it |
| `s3` | `documents` (SSE-KMS, claims documents), `logs` (ALB access logs) | Private, versioned, TLS-only, public access blocked |
| `route53` | Public zone, aliases `<domain>`, `staff.<domain>` → CloudFront, `origin.<domain>` → ALB | Customer and staff portal host names |
| `acm` | `origin.<domain>` (ALB) and `<domain>` + `staff.<domain>` (CloudFront), both in us-east-1 | CloudFront certificates must be in us-east-1, which is also the main region |
| `alb` | Internet-facing ALB, HTTPS listener (TLS 1.3/1.2), 403 default, forward rule on `X-Origin-Verify`, **ip** target group `ksys-<env>-kong` (port 8000, health check Kong `/status/ready` on 8100), access logs | Terraform owns the ALB and target group; the AWS Load Balancer Controller only registers the Kong pod IPs (TargetGroupBinding in the platform-addon repo) |
| `waf` | Web ACL (CloudFront scope): IP reputation, common rules, bad inputs, SQLi, 2000 req / 5 min per IP, staff allow-list, logs with auth headers redacted | Protects both portals and the API at the edge |
| `cloudfront` | Distribution with the ALB as its only origin, no caching, security headers, HTTP/3, function that adds `X-Ksys-Viewer-Host` | One entry point for both portals; the gateway learns which host the viewer used |
| `monitoring` | SNS topic (+ e-mail), alarms for ALB 5xx, API 5xx, unhealthy targets, p95 latency, RDS CPU, storage, memory, Valkey CPU and memory per node; dashboard; `/ksys/<env>/application` log group | On-call signal for the request path and the database |
| *(environment)* | Secrets Manager secret `ksys-<env>/app/db-password` | The single `DB_PASSWORD` of the six service logins |

## IAM roles

Every role trusts exactly one AWS service or one GitHub workflow, and has only the permissions
its job needs.

| Role | Created by | Assumed by | Permissions | Why it is needed |
|---|---|---|---|---|
| `ksys-<env>-eks-cluster` | `iam` | EKS control plane | `AmazonEKSClusterPolicy`; KMS use on the `eks` key | Manage cluster ENIs; encrypt Kubernetes secrets |
| `ksys-<env>-eks-node` | `iam` | EC2 worker nodes | `AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryPullOnly`, `AmazonSSMManagedInstanceCore` | Join the cluster, give pods VPC IPs, pull images, shell via SSM (no SSH keys) |
| `ksys-<env>-ebs-csi` | `iam` | `kube-system/ebs-csi-controller-sa` (Pod Identity) | `AmazonEBSCSIDriverPolicy` | Create and attach EBS volumes for persistent volumes |
| `ksys-<env>-app` | `iam` | `ksys/ksys-app` (Pod Identity) | Read `ksys-<env>/app/db-password`; read/write the documents bucket; KMS decrypt / data keys on `rds`, `s3` keys | The services read their DB password and store claim documents, with no keys in pods |
| `ksys-<env>-db-migrate` | `iam` | `ksys/ksys-db-migrate` (Pod Identity) | Read the RDS master secret and the app DB secret | The DB init job creates the six databases and service logins; app pods never see the master password |
| `ksys-<env>-rds-monitoring` | `iam` | RDS Enhanced Monitoring | `AmazonRDSEnhancedMonitoringRole` | OS-level database metrics every 60 s |
| `ksys-<env>-vpc-flow-logs` | `iam` | VPC Flow Logs | Write to `/aws/vpc/ksys-<env>-flow-logs` only | Network audit trail |
| `ksys-github-ecr-push` | `iam` (prod) | App repo CI, `main` branch only (GitHub OIDC) | ECR login + push to `ksys-life/*` | The central CI pushes images; its ARN is the `AWS_ROLE_ARN` org variable |
| `ksys-<env>-aws-lb-controller` | `iam` | `kube-system/aws-load-balancer-controller` (Pod Identity) | Upstream controller policy v3.7.1 | Create extra AWS load balancers from Kubernetes |
| `ksys-<env>-external-dns` | `iam` | `external-dns/external-dns` (Pod Identity) | Change records in this environment's zone only | DNS for Kubernetes hostnames |
| `ksys-<env>-external-secrets` | `iam` | `external-secrets/external-secrets` (Pod Identity) | Read `ksys-<env>/*` secrets (not the RDS master secret) | Sync Secrets Manager into Kubernetes |
| `ksys-<env>-cluster-autoscaler` | `iam` | `kube-system/cluster-autoscaler` (Pod Identity) | Scale only node groups tagged for this cluster | Add/remove nodes with demand |
| `ksys-terraform-plan-<env>` | `state-bootstrap` | This repo's pull requests (GitHub OIDC) | `ReadOnlyAccess` + state read + the Kong cache secret; **denied** S3 object reads outside state, every other secret, parameters, KMS decrypt outside Secrets Manager | `terraform plan` on PRs without exposing documents or database secrets |
| `ksys-terraform-apply-<env>` | `state-bootstrap` | This repo's jobs in GitHub environment `<env>` only | `AdministratorAccess` | `terraform apply` creates IAM, KMS, EKS and networking; prod waits for approval |

The four add-on roles (`aws-lb-controller`, `external-dns`, `external-secrets`,
`cluster-autoscaler`) and their Pod Identity links are created here; the add-ons themselves are
installed from the separate add-on repository, whose Helm values must use the namespaces and
service account names in the table.

The GitHub OIDC identity provider (one per AWS account) is created by `state-bootstrap` and
reused by `ksys-github-ecr-push`.

## Set up

Prerequisites: Terraform 1.17, AWS CLI v2 signed in as an admin of the account, a domain you
control.

### 1. Bootstrap state and CI roles (once, from your machine)

```bash
cd backend/state-bootstrap
terraform init
terraform apply
terraform output
```

Keep `backend/state-bootstrap/terraform.tfstate` safe (it is git-ignored). Set
`create_github_oidc_provider = false` if the account already has the GitHub provider.

### 2. Fill in the environment values

Edit `environments/<env>/terraform.tfvars`:

- `domain_name` (prod `ksyslife.example.com`, dev `dev.ksyslife.example.com`)
- `eks_public_access_cidrs` and `staff_allowed_cidrs`: your office / VPN public IPs
- `cluster_admin_arns`: the role you use for AWS access (for example the SSO admin role)
- `alarm_email`

### 3. Apply prod first (it owns ECR and the ECR push role), then dev

```bash
cd environments/prod
terraform init -backend-config=backend.hcl -backend-config="bucket=ksys-tfstate-prod-<account-id>"
terraform plan -out=tfplan
terraform apply tfplan
```

The first apply takes about 30–40 minutes (EKS, RDS Multi-AZ, CloudFront). It waits for the ACM
certificates, so **delegate DNS while it runs**: copy `dns_name_servers` from the Route 53 zone
to your registrar. For dev, add an NS record for `dev.<domain>` in the prod zone pointing to the
dev zone's name servers.

Commit `.terraform.lock.hcl` from each environment after the first init.

### 4. Connect GitHub

In **this** repository (Settings › Secrets and variables › Actions › Variables):

| Variable | Value (from `state-bootstrap` outputs) |
|---|---|
| `TF_STATE_BUCKET_DEV` / `TF_STATE_BUCKET_PROD` | `state_buckets` |
| `TF_PLAN_ROLE_ARN_DEV` / `TF_PLAN_ROLE_ARN_PROD` | `terraform_plan_role_arns` |
| `TF_APPLY_ROLE_ARN_DEV` / `TF_APPLY_ROLE_ARN_PROD` | `terraform_apply_role_arns` |

Create the environments **dev** and **prod** (Settings › Environments) and add required
reviewers to **prod**.

In the **organization** (for the app CI): `AWS_REGION = us-east-1` and
`AWS_ROLE_ARN = <prod output github_ecr_push_role_arn>`.

### 5. Set the application database password (once per environment)

Letters and digits only, as the services expect:

```bash
aws secretsmanager put-secret-value \
  --secret-id ksys-<env>/app/db-password \
  --secret-string "$(openssl rand -hex 24)"
```

It is set outside Terraform so the value never reaches Terraform state.

### 6. What the Kubernetes manifests must use

| Setting | Value |
|---|---|
| Namespace | `ksys` |
| Service account for the services | `ksys-app` (Pod Identity → `ksys-<env>-app`) |
| Service account for the DB init job | `ksys-db-migrate` (Pod Identity → `ksys-<env>-db-migrate`) |
| Gateway (Kong) | pods registered in target group `ksys-<env>-kong` by a TargetGroupBinding (platform-addon repo); Kong proxy port 8000, status port 8100 |
| Database host | output `rds_address`, port 5432, `sslmode=require` |
| Images | `<account>.dkr.ecr.us-east-1.amazonaws.com/ksys-life/<service>:<short-sha>` |
| Portals | the gateway serves the frontend pages itself. Every request arrives with `Host: origin.<domain>`; use header `X-Ksys-Viewer-Host` (`<domain>` or `staff.<domain>`) to pick the customer or staff portal, as ports 8080 / 8090 do locally |
| Kong rate limiting | plugin `policy: redis` (or `strategy: redis` for rate-limiting-advanced), host = output `kong_redis_endpoint`, port 6379, `ssl: true`; password from secret `ksys-<env>/kong/redis` via external-secrets into the data plane, referenced as a Kong vault value (for example `{vault://env/kong-redis-password}`) so it never sits in Konnect |
| Add-on service accounts | `kube-system/aws-load-balancer-controller`, `external-dns/external-dns`, `external-secrets/external-secrets`, `kube-system/cluster-autoscaler` (Pod Identity roles already exist) |
| Secrets in pods | via External Secrets (add-on repository) reading `ksys-<env>/...`; its role cannot read the RDS master secret |
| Health check | the ALB checks each Kong pod on `GET /status/ready` (port 8100); it turns healthy once the pod has its configuration from Konnect |

## Terraform CI

`.github/workflows/terraform-ci.yml`:

| Event | Jobs |
|---|---|
| Pull request | `terraform fmt`, `validate`, `tflint`, **Checkov** (fails on any failed check) → plan dev and prod with the read-only role; plans appear in the run summary |
| Push to `main` | Static checks → apply dev → apply prod after approval in the `prod` environment |

### Checkov

Run it locally before pushing:

```bash
pip install checkov==3.4.14
checkov --config-file .checkov.yaml
```

Accepted findings are skipped **next to the resource**, never globally, with the reason:

```hcl
resource "aws_ecr_repository" "this" {
  #checkov:skip=CKV_AWS_51:Tags are mutable on purpose: CI moves :latest
```

To accept a new finding, add a skip line with a real reason in the same pull request; reviewers
see the exception and the code together. Current skips: `grep -rn "checkov:skip" modules environments backend`.

## Cost notes

The main fixed costs: EKS control plane per cluster, NAT gateways (1 in dev, 3 in prod), RDS
(Multi-AZ doubles it in prod), ALB, the 4 KMS keys per environment, and WAF (web ACL + rules +
requests). Dev uses Spot nodes, one NAT gateway, a small single-AZ database and 2 AZs.

## Security notes

- No AWS access keys anywhere: GitHub uses OIDC roles, pods use EKS Pod Identity, nodes use SSM.
- State buckets: versioned, encrypted, TLS-only. The CloudFront–ALB header secret and the Kong
  cache AUTH token are stored in state, so state access is limited to the plan and apply roles and
  admins. Database passwords are never in state.
- Keep this repository **private** once real values are in `terraform.tfvars`. A public
  repository exposes your network layout and IP allow-lists.
