module "foundation" {
  source = "../../modules/gcp-foundation"

  project_id  = var.project_id
  region      = var.region
  name_prefix = "factory"
}

module "talos_image" {
  source = "../../modules/talos-image"

  project_id        = var.project_id
  image_bucket_name = module.foundation.talos_images_bucket_name
}

module "factory_cluster" {
  source = "../../modules/talos-cluster"

  project_id   = var.project_id
  region       = var.region
  zones        = var.zones
  cluster_name = var.cluster_name

  network_id   = module.foundation.network_id
  network_name = module.foundation.network_name
  subnet_id    = module.foundation.subnet_id
  admin_cidrs  = var.admin_cidrs

  talos_version         = module.talos_image.talos_version
  kubernetes_version    = var.kubernetes_version
  talos_image_self_link = module.talos_image.image_self_link
  talos_installer_image = module.talos_image.installer_image

  control_plane_count        = var.control_plane_count
  control_plane_machine_type = var.control_plane_machine_type
  worker_count               = var.worker_count
  worker_machine_type        = var.worker_machine_type
  worker_disk_gb             = var.worker_disk_gb
  worker_spot                = var.worker_spot
  disk_type                  = var.disk_type
}

module "flux_bootstrap" {
  source = "../../modules/flux-bootstrap"
  count  = var.flux_git_url != "" ? 1 : 0

  providers = {
    helm       = helm.cluster
    kubernetes = kubernetes
  }

  depends_on = [module.factory_cluster]

  revision                  = var.flux_bootstrap_revision
  flux_operator_version     = var.flux_operator_version
  flux_distribution_version = var.flux_distribution_version
  cluster_size              = var.flux_cluster_size

  git_url      = var.flux_git_url
  git_ref      = var.flux_git_ref
  cluster_path = var.flux_cluster_path
  git_username = var.flux_git_username
  git_token    = var.flux_git_token
  sops_age_key = var.flux_sops_age_key

  enable_ncps_s3_secret       = true
  ncps_s3_access_key_id       = module.foundation.nix_cache_hmac_access_id
  ncps_s3_secret_access_key   = module.foundation.nix_cache_hmac_secret
  enable_kelos_console_secret = true

  runtime_info = {
    CLUSTER_NAME          = module.factory_cluster.cluster_name
    GCP_PROJECT_ID        = var.project_id
    GCP_REGION            = var.region
    SUBNET_CIDR           = module.foundation.subnet_cidr
    ARTIFACT_REGISTRY_URL = module.foundation.artifact_registry_url
    ARTIFACTS_BUCKET_NAME = module.foundation.artifacts_bucket_name
    SOPS_KMS_KEY_ID       = module.foundation.sops_kms_key_id
  }
}
