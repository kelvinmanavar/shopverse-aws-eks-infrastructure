# ---------------------------------------------------------------------------
# App repo deploy roles (GitHub Actions OIDC -> ECR + EKS), one per environment
# ---------------------------------------------------------------------------
# Assumed by the application repo's deploy workflow (job with
# `environment: dev|prod` and `id-token: write`). They reuse the GitHub OIDC
# provider in oidc.tf. The per-cluster EKS access entries are created by each
# environment (modules/eks-deploy-access), because they need the cluster to
# exist. Resources are addressed by name/ARN pattern, so these roles can be
# applied before the clusters and ECR repositories exist.

data "aws_caller_identity" "current" {}

locals {
  app_immutable_sub_prefix = "repo:${var.github_org}@${var.github_owner_id}/${var.app_github_repo}@${var.app_github_repository_id}"

  app_deploy_environments = {
    dev = {
      environment_name = var.app_dev_environment_name
      cluster_name     = var.app_dev_cluster_name
      push_repos       = var.app_dev_ecr_repository_names
      pull_repos       = []
    }
    prod = {
      environment_name = var.app_prod_environment_name
      cluster_name     = var.app_prod_cluster_name
      push_repos       = var.app_prod_ecr_repository_names
      # Promotion: prod pulls the dev image (read-only), then pushes to prod.
      pull_repos = var.app_dev_ecr_repository_names
    }
  }

  ecr_arn_prefix = "arn:aws:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository"
  eks_arn_prefix = "arn:aws:eks:${var.aws_region}:${data.aws_caller_identity.current.account_id}:cluster"
}

data "aws_iam_policy_document" "app_deploy_trust" {
  for_each = local.app_deploy_environments

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Immutable repo pin (rename/transfer-proof).
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:repository_owner_id"
      values   = [var.github_owner_id]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:repository_id"
      values   = [var.app_github_repository_id]
    }

    # Exact immutable subject, no wildcards: only jobs bound to this GitHub
    # Environment of the app repo.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["${local.app_immutable_sub_prefix}:environment:${each.value.environment_name}"]
    }

    # Optional: only the reusable deploy workflow at a pinned ref.
    dynamic "condition" {
      for_each = var.app_job_workflow_ref == null ? [] : [var.app_job_workflow_ref]

      content {
        test     = "StringEquals"
        variable = "${local.oidc_host}:job_workflow_ref"
        values   = [condition.value]
      }
    }
  }
}

data "aws_iam_policy_document" "app_deploy" {
  for_each = local.app_deploy_environments

  # GetAuthorizationToken does not support resource-level permissions.
  statement {
    sid       = "EcrAuthToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "EcrPushOwnRepositories"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
    ]
    resources = [for name in each.value.push_repos : "${local.ecr_arn_prefix}/${name}"]
  }

  # Image promotion (prod only): read-only access to the source (dev) repos.
  dynamic "statement" {
    for_each = length(each.value.pull_repos) > 0 ? [1] : []

    content {
      sid    = "EcrPullPromotionSource"
      effect = "Allow"
      actions = [
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
        "ecr:DescribeImages",
      ]
      resources = [for name in each.value.pull_repos : "${local.ecr_arn_prefix}/${name}"]
    }
  }

  # Needed by `aws eks update-kubeconfig`. Kubernetes access itself comes from
  # the EKS access entry (Kubernetes group), not from IAM.
  statement {
    sid       = "EksDescribeOwnCluster"
    effect    = "Allow"
    actions   = ["eks:DescribeCluster"]
    resources = ["${local.eks_arn_prefix}/${each.value.cluster_name}"]
  }
}

resource "aws_iam_role" "app_deploy" {
  for_each = local.app_deploy_environments

  name                 = "${var.name_prefix}-${each.key}-github-deploy-role"
  description          = "GitHub Actions (${var.github_org}/${var.app_github_repo}, environment ${each.value.environment_name}) deploy role"
  assume_role_policy   = data.aws_iam_policy_document.app_deploy_trust[each.key].json
  max_session_duration = 3600

  tags = { Name = "${var.name_prefix}-${each.key}-github-deploy-role" }
}

resource "aws_iam_role_policy" "app_deploy" {
  for_each = local.app_deploy_environments

  name   = "${var.name_prefix}-${each.key}-github-deploy-policy"
  role   = aws_iam_role.app_deploy[each.key].id
  policy = data.aws_iam_policy_document.app_deploy[each.key].json
}
