output "flux_namespace" {
  description = "Namespace where Flux Operator reconciled the FluxInstance"
  value       = var.flux_namespace
}

output "cluster_path" {
  description = "GitOps repository path synced by FluxInstance"
  value       = var.cluster_path
}

output "git_url" {
  description = "GitOps repository URL synced by FluxInstance"
  value       = var.git_url
}
