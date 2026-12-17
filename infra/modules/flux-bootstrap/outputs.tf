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

output "kelos_console_token" {
  description = "Static auth token for the Kelos Web Console (empty if disabled)"
  value       = var.enable_kelos_console_secret ? (var.kelos_console_token != "" ? var.kelos_console_token : random_id.kelos_console_token[0].hex) : ""
  sensitive   = true
}
