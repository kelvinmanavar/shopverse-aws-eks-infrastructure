# ShopVerse AWS EKS Infrastructure

Terraform infrastructure-as-code for the ShopVerse platform on AWS, delivered
through a GitHub Actions CI/CD pipeline across two isolated environments
(`dev` and `prod`).

Repository: <https://github.com/kelvinmanavar/shopverse-aws-eks-infrastructure>

## Project values

| Setting | Value |
| ------- | ----- |
| GitHub org | `kelvinmanavar` |
| GitHub repo | `shopverse-aws-eks-infrastructure` |
| Default branch | `main` |
| AWS region | `ap-south-1` |
| Terraform | `1.16.x` (pinned, see `.terraform-version`) |
| AWS provider | `hashicorp/aws >= 6.28, < 7.0` |
| State backend | S3 with native locking (`use_lockfile`), no DynamoDB |

## What gets provisioned (per environment)

- **VPC** across 2 AZs — 2 public + 2 private subnets, NAT (single in dev, one
  per AZ in prod), and VPC flow logs to CloudWatch.
- **EKS** — Kubernetes `1.35`, private-only API endpoint, managed node group
  (`t3.small`, 1–2 nodes in both dev and prod), IRSA, KMS secret encryption, and an
  SSM-managed bastion (no public SSH) for reaching the private API.
- **RDS for MySQL** `8.4.11` — private subnets, KMS-encrypted, 3306 ingress only
  from the EKS cluster security group; dev `db.t3.micro` single-AZ (Free Tier),
  prod `db.t3.micro` Multi-AZ (deletion protection off, 1-day backups).
- **ECR** — one repository per service (`shopverse-frontend`,
  `shopverse-backend`), scan-on-push, lifecycle policy, KMS at rest (default:
  AWS-managed `aws/ecr` key).

## Repository layout

```
.
├── bootstrap/            # one-time: state bucket + GitHub OIDC + deploy roles
├── modules/              # reusable modules (hand-written, raw aws_* resources)
│   ├── tagging/          # standard tag map + name-prefix helper
│   ├── vpc/              # network foundation + flow logs
│   ├── eks/              # cluster, node group, IRSA, SSM bastion
│   ├── database/         # RDS for MySQL
│   └── ecr/              # container registries
├── environments/
│   ├── dev/              # dev root module (key: dev/terraform.tfstate)
│   └── prod/             # prod root module (key: prod/terraform.tfstate)
├── .github/workflows/
│   ├── ci-pull-request.yml   # fmt + validate + dev plan + PR summary (no apply)
│   └── cd-deploy.yml         # dev auto-apply (serialized) + gated prod apply
└── .terraform.lock.hcl   # single shared lock (dev & prod resolve identically)
```

## Deploy flow

1. **Bootstrap (once, by an admin).** Create the state bucket, the GitHub OIDC
   provider, and the two deployment roles. See
   [`bootstrap/README.md`](bootstrap/README.md) for the exact commands and the
   GitHub repository configuration (variables, secret, environments).
2. **Point the backends at the state bucket.** In `environments/dev/backend.tf`
   and `environments/prod/backend.tf`, replace
   `REPLACE_WITH_BOOTSTRAP_STATE_BUCKET` with the bucket name (or pass it via
   `-backend-config="bucket=..."`).
3. **Open a pull request.** CI runs `fmt -check`, `validate`, and a dev `plan`,
   then posts a single add/change/destroy summary comment. No apply runs on PRs.
4. **Merge to `main`.** CD auto-applies to `dev` (serialized), then plans `prod`
   and pauses on the `prod` GitHub Environment approval gate; on approval it
   applies the exact saved prod plan.

## GitHub repository configuration

The workflows read these (set them from the bootstrap outputs — details in
[`bootstrap/README.md`](bootstrap/README.md)):

- **Variables:** `AWS_REGION`, `TF_STATE_BUCKET`, `DEV_DEPLOY_ROLE_ARN`, `PROD_DEPLOY_ROLE_ARN`
- **Secret:** `DB_PASSWORD`
- **Environments:** `dev` (auto), `prod` (required reviewers, branch-restricted to
  `main`, 72-hour timeout)

## Local checks

```bash
terraform fmt -check -recursive

# validate a root module (no AWS credentials needed)
terraform -chdir=environments/dev  init -backend=false -lockfile=readonly && \
terraform -chdir=environments/dev  validate
```

Notw: **Authentication to AWS is keyless via GitHub OIDC — there are no long-lived AWS
access keys anywhere in this repository.**

## App repo deploys (GitHub Actions OIDC → ECR + EKS)

The application repo (<https://github.com/kelvinmanavar/shopverse-application>)
deploys with no long-lived AWS keys. The setup is split in two:

- **`bootstrap/app_deploy_roles.tf` (admin, one time):** IAM roles
  `app-dev-github-deploy-role` and `app-prod-github-deploy-role`. Trust uses the
  immutable subject `repo:<org>@<owner_id>/<repo>@<repo_id>:environment:<env>`
  (exact match), the `repository_owner_id` / `repository_id` claims, and the
  `job_workflow_ref` of the reusable deploy workflow. Permissions are
  `ecr:GetAuthorizationToken`, push/describe on that environment's ECR repos,
  and `eks:DescribeCluster` on that environment's cluster. The prod role also
  gets read-only pull on the dev repos for promotion.
- **`modules/eks-deploy-access` (each environment):** an EKS access entry
  (`STANDARD`, group `shopverse-deployers`, **no access policy**) that maps the
  role into the cluster. Kubernetes permissions come only from the app repo's
  `k8s/bootstrap/deployer-rbac.yaml`. The apply fails if the cluster's
  authentication mode is not `API` or `API_AND_CONFIG_MAP`.

**Order:** apply `bootstrap/` first. The environment plans look up the role by
name and fail with "couldn't find resource" until it exists. See
[`bootstrap/README.md`](bootstrap/README.md) for the apply command and role ARN
outputs.

### Manual GitHub steps (app repo)

1. Read the bootstrap outputs `app_dev_deploy_role_arn` and `app_prod_deploy_role_arn`.
2. In **Settings → Environments → dev**, add variable `AWS_ROLE_ARN` = dev role ARN.
3. In **Settings → Environments → prod**, add variable `AWS_ROLE_ARN` = prod role ARN.
4. On both Environments, also set every other variable `deploy-env.yaml` reads
   (for example the AWS region and cluster name: dev `app-dev-eks`, prod
   `app-prod-eks`; ECR repos `app-<env>-shopverse-frontend` / `-backend`).
5. On **prod**, enable **Required reviewers**, and restrict **Deployment
   branches** to `main`.
6. Environment names must be exactly `dev` and `prod`. If you rename them,
   change `app_dev_environment_name` / `app_prod_environment_name` in bootstrap.
7. Make sure `k8s/bootstrap/deployer-rbac.yaml` has been applied to each
   cluster (it binds the `shopverse-deployers` group).

Note: the EKS API endpoint is private-only. GitHub-hosted runners cannot reach
it, so `helm upgrade --install` needs a self-hosted runner inside the VPC (or
another network path) before the deploy job can succeed.
