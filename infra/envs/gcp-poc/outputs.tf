output "cluster_endpoint" {
  description = "Kubernetes API server endpoint"
  value       = module.factory_cluster.cluster_endpoint
}

output "control_plane_ips" {
  description = "External IPs of control plane nodes"
  value       = module.factory_cluster.control_plane_ips
}

output "worker_ips" {
  description = "External IPs of worker nodes"
  value       = module.factory_cluster.worker_ips
}

output "artifact_registry_url" {
  description = "GCP Artifact Registry OCI repository URL"
  value       = module.foundation.artifact_registry_url
}

output "sops_kms_key_id" {
  description = "Cloud KMS key ID for Flux SOPS secrets"
  value       = module.foundation.sops_kms_key_id
}

output "workload_identity_pool_name" {
  description = "GCP Workload Identity Pool resource name"
  value       = module.foundation.workload_identity_pool_name
}

output "workload_identity_audience" {
  description = "GCP WIF STS audience for External Secrets Operator"
  value       = module.gcp_wif.workload_identity_audience
}

output "external_secrets_sa_email" {
  description = "GCP Service Account email impersonated by External Secrets Operator"
  value       = module.gcp_wif.external_secrets_sa_email
}

output "talos_schematic_id" {
  description = "Talos Image Factory schematic ID (includes gVisor & binfmt-misc)"
  value       = module.talos_image.schematic_id
}

output "talos_installer_image" {
  description = "Talos installer image for safe in-place upgrades (talosctl upgrade --image ...)"
  value       = module.talos_image.installer_image
}

output "kubeconfig" {
  description = "Raw kubeconfig YAML (extract with: tofu output -raw kubeconfig > kubeconfig)"
  value       = module.factory_cluster.kubeconfig_raw
  sensitive   = true
}

output "talosconfig" {
  description = "Raw talosconfig YAML (extract with: tofu output -raw talosconfig > talosconfig)"
  value       = module.factory_cluster.talosconfig
  sensitive   = true
}

output "flux_bootstrapped" {
  description = "Whether Flux Operator bootstrap is enabled for this environment"
  value       = length(module.flux_bootstrap) > 0
}

output "flux_cluster_path" {
  description = "GitOps cluster path reconciled by FluxInstance"
  value       = var.flux_cluster_path
}

output "kelos_console_token" {
  description = "Static auth token for Kelos Web Console (extract with: tofu output -raw kelos_console_token)"
  value       = length(module.flux_bootstrap) > 0 ? module.flux_bootstrap[0].kelos_console_token : ""
  sensitive   = true
}
