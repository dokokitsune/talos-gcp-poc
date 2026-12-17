variable "project_id" {
  type        = string
  description = "GCP Project ID (also picked up from TF_VAR_project_id in .env)"
}

variable "region" {
  type        = string
  description = "GCP region"
  default     = "us-central1"
}

variable "zones" {
  type        = list(string)
  description = "GCP zones for node placement (a/b/f support t2a ARM64 in us-central1)"
  default     = ["us-central1-a", "us-central1-b", "us-central1-f"]
}

variable "impersonate_service_account" {
  type        = string
  description = "tf-worker Service Account email to impersonate (leave empty if running directly on a GCE tf-worker VM)"
  default     = ""
}

variable "cluster_name" {
  type        = string
  description = "Name of the Talos software factory cluster"
  default     = "factory-poc"
}

variable "admin_cidrs" {
  type        = list(string)
  description = "Your workstation IP CIDR(s) allowed to access Talos (:50000) and Kubernetes (:6443) APIs"
}

variable "kubernetes_version" {
  type        = string
  description = "Kubernetes version"
  default     = "1.33.1"
}

variable "control_plane_count" {
  type        = number
  description = "Number of control plane nodes"
  default     = 1
}

variable "control_plane_machine_type" {
  type        = string
  description = "Control plane machine type"
  default     = "t2a-standard-2"
}

variable "worker_count" {
  type        = number
  description = "Number of Spot agent worker nodes (set to 0 when idle to save credits)"
  default     = 1
}

variable "worker_machine_type" {
  type        = string
  description = "Worker machine type"
  default     = "t2a-standard-4"
}

variable "worker_disk_gb" {
  type        = number
  description = "Boot disk size in GB for worker nodes (shared by containerd, agent workspaces, and Nix store)"
  default     = 200
}

variable "worker_spot" {
  type        = bool
  description = "Use GCP Spot VMs for worker nodes"
  default     = true
}

variable "disk_type" {
  type        = string
  description = "Boot disk type (pd-balanced for t2a/e2, hyperdisk-balanced for c4a)"
  default     = "pd-balanced"
}

# --- Flux Operator Bootstrap ---

variable "flux_git_url" {
  type        = string
  description = "Git repository URL synced by Flux Operator (set to empty string to skip Flux bootstrap)"
  default     = "https://github.com/dokokitsune/talos-gcp-poc.git"
}

variable "flux_git_ref" {
  type        = string
  description = "Git ref synced by Flux Operator (e.g. refs/heads/main)"
  default     = "refs/heads/main"
}

variable "flux_cluster_path" {
  type        = string
  description = "Path within the Git repository reconciled by FluxInstance"
  default     = "clusters/ai-factory"
}

variable "flux_bootstrap_revision" {
  type        = number
  description = "Bump to re-run the Flux Operator bootstrap Job or reconcile managed secrets"
  default     = 1
}

variable "flux_operator_version" {
  type        = string
  description = "Flux Operator Helm chart version"
  default     = "0.65.0"
}

variable "flux_distribution_version" {
  type        = string
  description = "Flux distribution semver range reconciled by Flux Operator"
  default     = "2.x"
}

variable "flux_cluster_size" {
  type        = string
  description = "FluxInstance cluster sizing preset (small, medium, large)"
  default     = "small"
}

variable "flux_git_username" {
  type        = string
  description = "Username for HTTPS Git pull secret when flux_git_token is set"
  default     = "git"
}

variable "flux_git_token" {
  type        = string
  description = "Optional HTTPS token / PAT for private Git repository sync (prefer setting via TF_VAR_flux_git_token)"
  default     = ""
  sensitive   = true
}

variable "flux_sops_age_key" {
  type        = string
  description = "Optional SOPS age private key injected into flux-system/sops-age (prefer setting via TF_VAR_flux_sops_age_key)"
  default     = ""
  sensitive   = true
}
