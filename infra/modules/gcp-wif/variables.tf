variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "cluster_name" {
  type        = string
  description = "Kubernetes cluster name (used as the WIF provider ID)"
}

variable "name_prefix" {
  type        = string
  description = "Naming prefix for GCP service accounts"
  default     = "factory"
}

variable "oidc_bucket_name" {
  type        = string
  description = "Public GCS bucket storing OIDC discovery & JWKS documents"
}

variable "oidc_issuer_url" {
  type        = string
  description = "Public HTTPS OIDC issuer URL (https://storage.googleapis.com/<bucket>)"
}

variable "workload_identity_pool_id" {
  type        = string
  description = "GCP Workload Identity Pool ID from gcp-foundation"
}

variable "workload_identity_pool_name" {
  type        = string
  description = "Full GCP Workload Identity Pool resource name from gcp-foundation"
}

variable "cluster_endpoint" {
  type        = string
  description = "Cluster API endpoint (triggers JWKS republish if cluster is recreated)"
}

variable "kubeconfig_raw" {
  type        = string
  description = "Raw admin kubeconfig YAML used to read /openid/v1/jwks from kube-apiserver"
  sensitive   = true
}

variable "eso_namespace" {
  type        = string
  description = "Kubernetes namespace where External Secrets Operator runs"
  default     = "external-secrets"
}

variable "eso_service_account_name" {
  type        = string
  description = "Kubernetes ServiceAccount name used by External Secrets Operator"
  default     = "external-secrets"
}
