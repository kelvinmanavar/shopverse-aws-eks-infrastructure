variable "aws_region" {
  description = "AWS region for the state bucket and IAM resources."
  type        = string
  default     = "ap-south-1"
}

variable "owner" {
  description = "Owning team or operations contact (tag)."
  type        = string
  default     = "platform-team"
}

variable "cost_center" {
  description = "Cost-allocation group (tag)."
  type        = string
  default     = "shopverse-engineering"
}

variable "state_bucket_name" {
  description = "Globally-unique name for the S3 bucket that stores Terraform remote state for all environments."
  type        = string
}

variable "github_org" {
  description = "GitHub organization (or user) that owns the repository, e.g. 'my-org'."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name (without the org), e.g. 'shopverse-aws-eks-infrastructure'. Used only for documentation/tagging; trust pinning uses the immutable numeric IDs below."
  type        = string
}

variable "github_owner_id" {
  description = "Immutable numeric account ID of the GitHub org/user that owns the repo (OIDC claim repository_owner_id)."
  type        = string
}

variable "github_repository_id" {
  description = "Immutable numeric ID of the GitHub repository (OIDC claim repository_id)."
  type        = string
}

variable "default_branch" {
  description = "Protected default branch. The prod deployment role may only be assumed from runs on this branch."
  type        = string
  default     = "main"
}

variable "prod_environment_name" {
  description = "Name of the GitHub Environment the prod CD job runs in (the `environment:` value in cd-deploy.yml). GitHub scopes the OIDC token subject as `...:environment:<name>`, so this must match the workflow exactly or the prod role trust policy will reject the assumption."
  type        = string
  default     = "prod"
}

variable "name_prefix" {
  description = "Base prefix for IAM resource names."
  type        = string
  default     = "app"
}

# ---------------------------------------------------------------------------
# Application repo (deploys images to ECR and Helm releases to EKS)
# ---------------------------------------------------------------------------
# github_org and github_owner_id above are reused: both repos belong to the
# same account.

variable "app_github_repo" {
  description = "Application repository name (without the org) whose workflows deploy to EKS."
  type        = string
  default     = "shopverse-application"
}

variable "app_github_repository_id" {
  description = "Immutable numeric ID of the application repository (OIDC claim repository_id). Look up with: gh api repos/<org>/<app-repo> --jq .id"
  type        = string
  default     = "1460956961"
}

variable "app_dev_environment_name" {
  description = "GitHub Environment name of the app repo's dev deploy job (`environment:` value). GitHub scopes the OIDC subject as `...:environment:<name>`, so it must match exactly."
  type        = string
  default     = "dev"
}

variable "app_prod_environment_name" {
  description = "GitHub Environment name of the app repo's prod deploy job (`environment:` value). Must match the workflow exactly."
  type        = string
  default     = "prod"
}

variable "app_job_workflow_ref" {
  description = "Optional exact job_workflow_ref of the app repo's reusable deploy workflow, e.g. 'org/repo/.github/workflows/deploy-env.yaml@refs/heads/main'. Null disables workflow pinning."
  type        = string
  default     = "kelvinmanavar/shopverse-application/.github/workflows/deploy-env.yaml@refs/heads/main"
}

variable "app_dev_cluster_name" {
  description = "Name of the dev EKS cluster the dev app deploy role may describe."
  type        = string
  default     = "app-dev-eks"
}

variable "app_prod_cluster_name" {
  description = "Name of the prod EKS cluster the prod app deploy role may describe."
  type        = string
  default     = "app-prod-eks"
}

variable "app_dev_ecr_repository_names" {
  description = "Full names of the dev ECR repositories. The dev role may push to and describe these; the prod role may only pull from them (promotion)."
  type        = list(string)
  default     = ["app-dev-shopverse-frontend", "app-dev-shopverse-backend"]
}

variable "app_prod_ecr_repository_names" {
  description = "Full names of the prod ECR repositories. The prod role may push to and describe these."
  type        = list(string)
  default     = ["app-prod-shopverse-frontend", "app-prod-shopverse-backend"]
}
