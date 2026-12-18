output "workload_identity_provider_name" {
  description = "Full resource name of the Workload Identity Pool OIDC Provider"
  value       = google_iam_workload_identity_pool_provider.k8s.name
}

output "workload_identity_audience" {
  description = "STS audience string (//iam.googleapis.com/...) for External Secrets Operator WIF"
  value       = "//iam.googleapis.com/${google_iam_workload_identity_pool_provider.k8s.name}"
}

output "external_secrets_sa_email" {
  description = "GCP Service Account email impersonated by External Secrets Operator"
  value       = google_service_account.external_secrets.email
}
