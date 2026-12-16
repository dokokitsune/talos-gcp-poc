output "network_id" {
  description = "VPC network ID"
  value       = google_compute_network.this.id
}

output "network_name" {
  description = "VPC network name"
  value       = google_compute_network.this.name
}

output "subnet_id" {
  description = "Regional subnet ID"
  value       = google_compute_subnetwork.this.id
}

output "subnet_cidr" {
  description = "Regional subnet IPv4 CIDR"
  value       = google_compute_subnetwork.this.ip_cidr_range
}

output "talos_images_bucket_name" {
  description = "GCS bucket for staging Talos raw disk tarballs"
  value       = google_storage_bucket.talos_images.name
}

output "artifacts_bucket_name" {
  description = "GCS bucket for software factory artifacts & caches"
  value       = google_storage_bucket.artifacts.name
}

output "nix_cache_hmac_access_id" {
  description = "S3-interop HMAC Access ID scoped strictly to the artifacts bucket for ncps"
  value       = google_storage_hmac_key.nix_cache.access_id
  sensitive   = true
}

output "nix_cache_hmac_secret" {
  description = "S3-interop HMAC Secret scoped strictly to the artifacts bucket for ncps"
  value       = google_storage_hmac_key.nix_cache.secret
  sensitive   = true
}

output "oidc_bucket_name" {
  description = "GCS bucket for Kubernetes OIDC discovery documents"
  value       = google_storage_bucket.oidc.name
}

output "oidc_issuer_url" {
  description = "Public HTTPS issuer URL backed by the OIDC GCS bucket"
  value       = "https://storage.googleapis.com/${google_storage_bucket.oidc.name}"
}

output "artifact_registry_url" {
  description = "Artifact Registry Docker/OCI endpoint"
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.factory.repository_id}"
}

output "sops_kms_key_id" {
  description = "Cloud KMS crypto key ID for Flux SOPS decryption"
  value       = google_kms_crypto_key.sops.id
}

output "workload_identity_pool_id" {
  description = "Workload Identity Pool ID"
  value       = google_iam_workload_identity_pool.k8s.workload_identity_pool_id
}

output "workload_identity_pool_name" {
  description = "Full resource name of the Workload Identity Pool"
  value       = google_iam_workload_identity_pool.k8s.name
}
