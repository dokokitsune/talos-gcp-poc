variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "region" {
  type        = string
  description = "GCP region"
  default     = "us-central1"
}

variable "zones" {
  type        = list(string)
  description = "GCP zones to distribute nodes across (us-central1 a/b/f all support t2a ARM64)"
  default     = ["us-central1-a", "us-central1-b", "us-central1-f"]
}

variable "cluster_name" {
  type        = string
  description = "Kubernetes / Talos cluster name (lowercase alphanumeric + hyphens)"
}

variable "network_id" {
  type        = string
  description = "VPC network ID from gcp-foundation"
}

variable "network_name" {
  type        = string
  description = "VPC network name from gcp-foundation"
}

variable "subnet_id" {
  type        = string
  description = "Regional subnet ID from gcp-foundation"
}

variable "subnet_cidr" {
  type        = string
  description = "Regional subnet IPv4 CIDR (allowed IP prefix for bootstrap kubelet-csr-approver)"
  default     = "10.10.0.0/20"
}

variable "admin_cidrs" {
  type        = list(string)
  description = "CIDR ranges allowed to reach the Talos API (:50000) (e.g. [\"YOUR_IP/32\"])"
}

variable "expose_ingress" {
  type        = bool
  description = "Open TCP 80/443 to worker nodes (only if terminating Ingress/webhooks directly on workers)"
  default     = false
}

variable "talos_version" {
  type        = string
  description = "Talos Linux version"
  default     = "v1.14.8"
}

variable "kubernetes_version" {
  type        = string
  description = "Kubernetes version to deploy"
  default     = "1.33.1"
}

variable "cilium_version" {
  type        = string
  description = "Cilium Helm chart version rendered into Talos KubeInlineManifestConfig for bootstrap"
  default     = "1.17.4"
}

variable "kubelet_csr_approver_version" {
  type        = string
  description = "PostFinance kubelet-csr-approver Helm chart version rendered into Talos KubeInlineManifestConfig for bootstrap"
  default     = "1.2.16"
}

variable "talos_image_self_link" {
  type        = string
  description = "GCE image self_link from talos-image module"
}

variable "talos_installer_image" {
  type        = string
  description = "Talos Image Factory installer image URL for in-place talosctl upgrades"
}

variable "control_plane_count" {
  type        = number
  description = "Number of control plane nodes (1 for lean POC, 3 for HA)"
  default     = 1
}

variable "control_plane_machine_type" {
  type        = string
  description = "GCE machine type for control plane nodes (t2a-standard-2 for ARM64, e2-standard-2 for AMD64)"
  default     = "t2a-standard-2"
}

variable "control_plane_disk_gb" {
  type        = number
  description = "Boot disk size in GB for control plane nodes"
  default     = 30
}

variable "worker_count" {
  type        = number
  description = "Number of worker nodes (can be scaled to 0 when idle)"
  default     = 1
}

variable "worker_machine_type" {
  type        = string
  description = "GCE machine type for worker nodes (t2a-standard-4 for ARM64, e2-standard-4 for AMD64)"
  default     = "t2a-standard-4"
}

variable "worker_disk_gb" {
  type        = number
  description = "Boot disk size in GB for worker nodes (size generously for agent image/repo/nix caches)"
  default     = 200
}

variable "worker_spot" {
  type        = bool
  description = "Run worker nodes as GCP Spot VMs (~45% cheaper, auto-restarted by stateful MIG)"
  default     = true
}

variable "disk_type" {
  type        = string
  description = "GCE boot disk type (pd-balanced for t2a/e2, hyperdisk-balanced for c4a)"
  default     = "pd-balanced"
}

variable "allow_scheduling_on_control_planes" {
  type        = bool
  description = "Allow scheduling general workloads on control plane nodes (keep false for security isolation)"
  default     = false
}

variable "oidc_issuer_url" {
  type        = string
  description = "Optional public GCS OIDC issuer URL for GCP Workload Identity Federation"
  default     = ""
}

variable "worker_node_labels" {
  type        = map(string)
  description = "Kubernetes labels applied to worker nodes via Talos v1.14 KubeNodeConfig"
  default = {
    "workload" = "agents"
  }
}

variable "extra_controlplane_patches" {
  type        = list(string)
  description = "Additional Talos v1.14 multi-document YAML patches for control plane nodes"
  default     = []
}

variable "extra_worker_patches" {
  type        = list(string)
  description = "Additional Talos v1.14 multi-document YAML patches for worker nodes"
  default     = []
}
