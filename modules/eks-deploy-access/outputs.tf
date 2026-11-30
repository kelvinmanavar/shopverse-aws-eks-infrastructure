output "access_entry_arn" {
  description = "ARN of the EKS access entry for the GitHub deploy role."
  value       = aws_eks_access_entry.deploy.access_entry_arn
}
