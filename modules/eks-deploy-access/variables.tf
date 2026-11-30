variable "name_prefix" {
  description = "Resolved environment-keyed name prefix (e.g. 'app-dev'), from the tagging module."
  type        = string
}

variable "tags" {
  description = "Standard tag map from the tagging module."
  type        = map(string)
}

variable "role_name" {
  description = "Name of the existing GitHub deploy IAM role (created by bootstrap/app_deploy_roles.tf) to map into the cluster."
  type        = string
}

variable "cluster_name" {
  description = "Name of this environment's EKS cluster."
  type        = string
}

variable "cluster_authentication_mode" {
  description = "Authentication mode reported by the cluster. Must be API or API_AND_CONFIG_MAP for access entries to work."
  type        = string
}

variable "kubernetes_groups" {
  description = "Kubernetes groups the role is mapped to. Permissions come from RBAC bindings in the app repo (k8s/bootstrap/deployer-rbac.yaml)."
  type        = list(string)
  default     = ["shopverse-deployers"]
}
