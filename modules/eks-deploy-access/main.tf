# ---------------------------------------------------------------------------
# EKS access entry for the app repo's GitHub deploy role (one per env)
# ---------------------------------------------------------------------------
# The IAM role itself (OIDC trust, ECR and eks:DescribeCluster permissions) is
# created once by bootstrap/app_deploy_roles.tf. Only the cluster-side mapping
# lives here, because it needs the cluster to exist and shares its lifecycle.
#
# The role is mapped to a Kubernetes group whose permissions come from the app
# repo's k8s/bootstrap/deployer-rbac.yaml. Deliberately NO
# aws_eks_access_policy_association: attaching an AccessPolicy such as
# AmazonEKSClusterAdminPolicy would grant far more than the RBAC allows.

data "aws_iam_role" "deploy" {
  name = var.role_name
}

resource "aws_eks_access_entry" "deploy" {
  cluster_name      = var.cluster_name
  principal_arn     = data.aws_iam_role.deploy.arn
  type              = "STANDARD"
  kubernetes_groups = var.kubernetes_groups

  tags = merge(var.tags, { Name = "${var.name_prefix}-github-deploy-access-entry" })

  lifecycle {
    precondition {
      condition     = contains(["API", "API_AND_CONFIG_MAP"], var.cluster_authentication_mode)
      error_message = "EKS access entries require authentication_mode API or API_AND_CONFIG_MAP; the cluster reports '${var.cluster_authentication_mode}'."
    }
  }
}
