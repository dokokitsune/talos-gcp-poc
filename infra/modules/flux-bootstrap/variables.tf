variable "revision" {
  type        = number
  description = "Bootstrap revision number; bump to re-run the bootstrap Job or reconcile managed secrets"
  default     = 1
}

variable "flux_namespace" {
  type        = string
  description = "Namespace where the FluxInstance and Flux controllers run"
  default     = "flux-system"
}

variable "flux_operator_version" {
  type        = string
  description = "Flux Operator Helm chart version (oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator)"
  default     = "0.65.0"
}

variable "flux_distribution_version" {
  type        = string
  description = "Flux distribution semver range reconciled by Flux Operator (e.g. 2.x, 2.9.x)"
  default     = "2.x"
}

variable "cluster_size" {
  type        = string
  description = "FluxInstance cluster sizing preset (small, medium, large)"
  default     = "small"

  validation {
    condition     = contains(["small", "medium", "large"], var.cluster_size)
    error_message = "cluster_size must be one of: small, medium, large."
  }
}

variable "git_url" {
  type        = string
  description = "Git repository URL synced by FluxInstance (e.g. https://github.com/org/repo.git)"
}

variable "git_ref" {
  type        = string
  description = "Git ref synced by FluxInstance (e.g. refs/heads/main)"
  default     = "refs/heads/main"
}

variable "cluster_path" {
  type        = string
  description = "Path within the Git repository reconciled by FluxInstance"
  default     = "clusters/ai-factory"
}

variable "git_pull_secret_name" {
  type        = string
  description = "Name of the pull Secret in flux_namespace for private Git repositories (auto-set to flux-system when git_token is provided)"
  default     = ""
}

variable "git_username" {
  type        = string
  description = "Username stored in the Git pull Secret when git_token is provided"
  default     = "git"
}

variable "git_token" {
  type        = string
  description = "Optional HTTPS token / PAT for private Git repository sync"
  default     = ""
  sensitive   = true
}

variable "sops_age_key" {
  type        = string
  description = "Optional SOPS age private key (AGE-SECRET-KEY-...) injected into flux_namespace for Flux decryption"
  default     = ""
  sensitive   = true
}

variable "sops_secret_name" {
  type        = string
  description = "Kubernetes Secret name in flux_namespace storing age.agekey when sops_age_key is provided"
  default     = "sops-age"
}

variable "runtime_info" {
  type        = map(string)
  description = "Key-value pairs written to the flux-runtime-info ConfigMap for Flux Kustomization postBuild substitution"
  default     = {}
}

variable "enable_ncps_s3_secret" {
  type        = bool
  description = "Create the ncps namespace and S3/GCS HMAC credentials Secret (must be known at plan time)"
  default     = false
}

variable "ncps_namespace" {
  type        = string
  description = "Kubernetes namespace where the ncps S3 credentials Secret is created"
  default     = "ncps"
}

variable "ncps_s3_secret_name" {
  type        = string
  description = "Kubernetes Secret name for ncps S3/GCS HMAC credentials"
  default     = "ncps-s3-credentials"
}

variable "ncps_s3_access_key_id" {
  type        = string
  description = "Optional S3/GCS HMAC Access ID injected for ncps"
  default     = ""
  sensitive   = true
}

variable "ncps_s3_secret_access_key" {
  type        = string
  description = "Optional S3/GCS HMAC Secret Key injected for ncps"
  default     = ""
  sensitive   = true
}

variable "enable_kelos_console_secret" {
  type        = bool
  description = "Pre-create the kelos-system namespace and static-token auth Secret for kelos-console-server"
  default     = false
}

variable "kelos_namespace" {
  type        = string
  description = "Kubernetes namespace where Kelos and its console auth Secret live"
  default     = "kelos-system"
}

variable "kelos_console_secret_name" {
  type        = string
  description = "Kubernetes Secret name storing the Kelos Console static auth token"
  default     = "kelos-console-auth"
}

variable "kelos_console_token" {
  type        = string
  description = "Optional static token for Kelos Console (auto-generated if left empty)"
  default     = ""
  sensitive   = true
}

variable "instance_yaml" {
  type        = string
  description = "Optional raw FluxInstance YAML override (if empty, generated from module variables)"
  default     = ""
}

variable "timeout" {
  type        = string
  description = "Shared timeout for FluxInstance readiness and Helm release install"
  default     = "10m"
}

variable "disable_openapi_validation" {
  type        = bool
  description = "Skip Helm OpenAPI schema validation during bootstrap"
  default     = false
}

variable "debug_on_failure" {
  type        = bool
  description = "Stream bootstrap Job logs via kubectl if bootstrap fails"
  default     = false
}
