output "cluster_name" {
  description = "Cluster name"
  value       = var.cluster_name
}

output "cluster_endpoint" {
  description = "Health-checked Global TCP Proxy LB endpoint for kube-apiserver"
  value       = local.cluster_endpoint
}

output "api_lb_ip" {
  description = "Global static IP of the Kubernetes API TCP Proxy Load Balancer"
  value       = local.api_lb_ip
}

output "control_plane_ips" {
  description = "External IPs of control plane nodes (for Talos API :50000)"
  value       = local.cp_ips
}

output "worker_ips" {
  description = "Static external IPs of stateful MIG worker nodes (for Talos API :50000)"
  value       = local.worker_ips
}

output "control_plane_service_account_email" {
  description = "Least-privilege GCP Service Account attached to control plane nodes"
  value       = google_service_account.controlplane.email
}

output "worker_service_account_email" {
  description = "Read-only GCP Service Account attached to worker nodes"
  value       = google_service_account.worker.email
}

output "talos_installer_image" {
  description = "Talos Image Factory installer image for safe in-place upgrades via talosctl upgrade"
  value       = var.talos_installer_image
}

output "kubeconfig_raw" {
  description = "Raw kubeconfig YAML"
  value       = talos_cluster_kubeconfig.this.kubeconfig_raw
  sensitive   = true
}

output "kubernetes_client_configuration" {
  description = "Structured client config for wiring into downstream providers"
  value       = talos_cluster_kubeconfig.this.kubernetes_client_configuration
  sensitive   = true
}

output "talosconfig" {
  description = "Raw talosconfig YAML for talosctl"
  value       = data.talos_client_configuration.this.talos_config
  sensitive   = true
}
