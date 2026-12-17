locals {
  apis = toset([
    "compute.googleapis.com",
    "storage.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudkms.googleapis.com",
    "secretmanager.googleapis.com",
    "iap.googleapis.com",
    "sts.googleapis.com",
  ])
}

resource "google_project_service" "this" {
  for_each = local.apis

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# --- Networking ---

resource "google_compute_network" "this" {
  name                    = "${var.name_prefix}-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false

  depends_on = [google_project_service.this["compute.googleapis.com"]]
}

resource "google_compute_subnetwork" "this" {
  name                     = "${var.name_prefix}-${var.region}"
  project                  = var.project_id
  region                   = var.region
  network                  = google_compute_network.this.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true
}

# --- Artifact Registry (ARM64 / Multi-arch OCI images & Helm charts) ---

resource "google_artifact_registry_repository" "factory" {
  location      = var.region
  project       = var.project_id
  repository_id = "${var.name_prefix}-oci"
  description   = "OCI container & Helm repository for the software factory"
  format        = "DOCKER"

  depends_on = [google_project_service.this["artifactregistry.googleapis.com"]]
}

# --- GCS Buckets ---

resource "google_storage_bucket" "talos_images" {
  name                        = "${var.project_id}-talos-images"
  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = var.force_destroy_buckets

  depends_on = [
    google_project_service.this["storage.googleapis.com"],
    google_project_service.this["compute.googleapis.com"],
  ]
}

resource "google_storage_bucket" "artifacts" {
  name                        = "${var.project_id}-factory-artifacts"
  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = var.force_destroy_buckets

  versioning {
    enabled = true
  }

  depends_on = [google_project_service.this["storage.googleapis.com"]]
}

# Least-privilege Service Account & S3-interop HMAC key scoped strictly to the artifacts bucket (used by ncps)
resource "google_service_account" "nix_cache" {
  project      = var.project_id
  account_id   = "${var.name_prefix}-nix-cache"
  display_name = "Nix binary cache (ncps) storage writer for ${var.name_prefix}"

  depends_on = [google_project_service.this["iam.googleapis.com"]]
}

resource "google_storage_bucket_iam_member" "nix_cache_artifacts" {
  bucket = google_storage_bucket.artifacts.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.nix_cache.email}"
}

resource "google_storage_hmac_key" "nix_cache" {
  project               = var.project_id
  service_account_email = google_service_account.nix_cache.email

  depends_on = [google_storage_bucket_iam_member.nix_cache_artifacts]
}

# Public read bucket for self-managed Talos OIDC discovery docs (used by GCP Workload Identity Federation)
resource "google_storage_bucket" "oidc" {
  name                        = "${var.project_id}-k8s-oidc"
  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = var.force_destroy_buckets

  depends_on = [google_project_service.this["storage.googleapis.com"]]
}

resource "google_storage_bucket_iam_member" "oidc_public_read" {
  bucket = google_storage_bucket.oidc.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

# --- Cloud KMS (Flux SOPS encryption) ---

resource "google_kms_key_ring" "sops" {
  name     = "${var.name_prefix}-sops"
  project  = var.project_id
  location = var.region

  depends_on = [google_project_service.this["cloudkms.googleapis.com"]]
}

resource "google_kms_crypto_key" "sops" {
  name                       = "flux-sops"
  key_ring                   = google_kms_key_ring.sops.id
  rotation_period            = "7776000s" # 90 days
  destroy_scheduled_duration = "2592000s" # 30-day recovery window if ever scheduled for destruction

  # Prevent accidental teardown from scheduling key versions for destruction and stranding SOPS secrets.
  lifecycle {
    prevent_destroy = true
  }
}

# --- Workload Identity Pool (for keyless K8s pod auth to GCP) ---

resource "google_iam_workload_identity_pool" "k8s" {
  project                   = var.project_id
  workload_identity_pool_id = "${var.name_prefix}-k8s"
  display_name              = "${var.name_prefix} Kubernetes WIF Pool"
  description               = "Workload Identity Pool for self-managed Talos Kubernetes clusters"

  depends_on = [google_project_service.this["iam.googleapis.com"]]
}
