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

  network_id      = module.foundation.network_id
  network_name    = module.foundation.network_name
  subnet_id       = module.foundation.subnet_id
  subnet_cidr     = module.foundation.subnet_cidr
  admin_cidrs     = var.admin_cidrs
  oidc_issuer_url = module.foundation.oidc_issuer_url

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

module "gcp_wif" {
  source = "../../modules/gcp-wif"

  project_id                  = var.project_id
  cluster_name                = module.factory_cluster.cluster_name
  name_prefix                 = "factory"
  oidc_bucket_name            = module.foundation.oidc_bucket_name
  oidc_issuer_url             = module.foundation.oidc_issuer_url
  workload_identity_pool_id   = module.foundation.workload_identity_pool_id
  workload_identity_pool_name = module.foundation.workload_identity_pool_name
  cluster_endpoint            = module.factory_cluster.cluster_endpoint
  kubeconfig_raw              = module.factory_cluster.kubeconfig_raw
}

module "flux_bootstrap" {
  source = "../../modules/flux-bootstrap"
  count  = var.flux_git_url != "" ? 1 : 0

  providers = {
    helm       = helm.cluster
    kubernetes = kubernetes
  }

  depends_on = [
    module.factory_cluster,
    module.gcp_wif,
  ]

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

  enable_kelos_console_secret = true

  runtime_info = {
    CLUSTER_NAME          = module.factory_cluster.cluster_name
    GCP_PROJECT_ID        = var.project_id
    GCP_REGION            = var.region
    SUBNET_CIDR           = module.foundation.subnet_cidr
    ARTIFACT_REGISTRY_URL = module.foundation.artifact_registry_url
    ARTIFACTS_BUCKET_NAME = module.foundation.artifacts_bucket_name
    SOPS_KMS_KEY_ID       = module.foundation.sops_kms_key_id
    GCP_WIF_AUDIENCE      = module.gcp_wif.workload_identity_audience
    ESO_GCP_SA_EMAIL      = module.gcp_wif.external_secrets_sa_email
  }
}
