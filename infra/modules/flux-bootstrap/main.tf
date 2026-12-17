locals {
  effective_pull_secret = (
    var.git_pull_secret_name != "" ? var.git_pull_secret_name :
    var.git_token != "" ? "flux-system" : ""
  )

  sync_spec = merge(
    {
      kind = "GitRepository"
      url  = var.git_url
      ref  = var.git_ref
      path = var.cluster_path
    },
    local.effective_pull_secret != "" ? {
      pullSecret = local.effective_pull_secret
    } : {},
  )

  sops_kustomize_patches = var.sops_age_key != "" ? [
    {
      patch = yamlencode([
        {
          op   = "add"
          path = "/spec/decryption"
          value = {
            provider = "sops"
            secretRef = {
              name = var.sops_secret_name
            }
          }
        }
      ])
      target = {
        kind = "Kustomization"
      }
    }
  ] : []

  generated_instance_yaml = yamlencode({
    apiVersion = "fluxcd.controlplane.io/v1"
    kind       = "FluxInstance"
    metadata = {
      name      = "flux"
      namespace = var.flux_namespace
    }
    spec = merge(
      {
        distribution = {
          version  = var.flux_distribution_version
          registry = "ghcr.io/fluxcd"
        }
        components = [
          "source-controller",
          "kustomize-controller",
          "helm-controller",
          "notification-controller",
        ]
        cluster = {
          type          = "kubernetes"
          size          = var.cluster_size
          multitenant   = false
          networkPolicy = true
          domain        = "cluster.local"
        }
        sync = local.sync_spec
      },
      length(local.sops_kustomize_patches) > 0 ? {
        kustomize = {
          patches = local.sops_kustomize_patches
        }
      } : {},
    )
  })

  git_secret_yaml = var.git_token != "" ? yamlencode({
    apiVersion = "v1"
    kind       = "Secret"
    metadata = {
      name      = local.effective_pull_secret
      namespace = var.flux_namespace
    }
    type = "Opaque"
    stringData = {
      username = var.git_username
      password = var.git_token
    }
  }) : ""

  sops_secret_yaml = var.sops_age_key != "" ? yamlencode({
    apiVersion = "v1"
    kind       = "Secret"
    metadata = {
      name      = var.sops_secret_name
      namespace = var.flux_namespace
    }
    type = "Opaque"
    stringData = {
      "age.agekey" = var.sops_age_key
    }
  }) : ""

  secrets_list = compact([local.git_secret_yaml, local.sops_secret_yaml])
  secrets_yaml = length(local.secrets_list) > 0 ? join("\n---\n", local.secrets_list) : ""
}

module "flux_operator_bootstrap" {
  source  = "controlplaneio-fluxcd/flux-operator-bootstrap/kubernetes"
  version = "~> 0.10.0"

  revision                   = var.revision
  timeout                    = var.timeout
  disable_openapi_validation = var.disable_openapi_validation
  debug_on_failure           = var.debug_on_failure

  gitops_resources = {
    instance_yaml = var.instance_yaml != "" ? var.instance_yaml : local.generated_instance_yaml
    operator_chart = {
      version = var.flux_operator_version
    }
  }

  managed_resources = merge(
    local.secrets_yaml != "" ? {
      secrets_yaml = local.secrets_yaml
    } : {},
    length(var.runtime_info) > 0 ? {
      runtime_info = {
        data = var.runtime_info
      }
    } : {},
  )
}

# Pre-create the ncps namespace and S3/GCS HMAC credentials Secret so Flux's ncps HelmRelease can
# mount it immediately without committing static keys to Git.
resource "kubernetes_namespace_v1" "ncps" {
  count = var.enable_ncps_s3_secret ? 1 : 0

  metadata {
    name = var.ncps_namespace
  }

  lifecycle {
    ignore_changes = [
      metadata[0].labels,
      metadata[0].annotations,
    ]
  }
}

resource "kubernetes_secret_v1" "ncps_s3_credentials" {
  count = var.enable_ncps_s3_secret ? 1 : 0

  metadata {
    name      = var.ncps_s3_secret_name
    namespace = kubernetes_namespace_v1.ncps[0].metadata[0].name
  }

  type = "Opaque"

  data = {
    "access-key-id"     = var.ncps_s3_access_key_id
    "secret-access-key" = var.ncps_s3_secret_access_key
  }
}

# Pre-create the Kelos Console static-token Secret so kelos-console-server boots cleanly
# during Flux reconciliation without committing credentials to Git.
resource "random_id" "kelos_console_token" {
  count       = var.enable_kelos_console_secret ? 1 : 0
  byte_length = 32
}

resource "kubernetes_namespace_v1" "kelos" {
  count = var.enable_kelos_console_secret ? 1 : 0

  metadata {
    name = var.kelos_namespace
  }

  lifecycle {
    ignore_changes = [
      metadata[0].labels,
      metadata[0].annotations,
    ]
  }
}

resource "kubernetes_secret_v1" "kelos_console_auth" {
  count = var.enable_kelos_console_secret ? 1 : 0

  metadata {
    name      = var.kelos_console_secret_name
    namespace = kubernetes_namespace_v1.kelos[0].metadata[0].name
  }

  type = "Opaque"

  data = {
    token = var.kelos_console_token != "" ? var.kelos_console_token : random_id.kelos_console_token[0].hex
  }
}
