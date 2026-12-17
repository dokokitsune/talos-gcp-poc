terraform {
  required_version = ">= 1.11.0"

  backend "gcs" {
    # Configured via: tofu init -backend-config=backend.hcl
    prefix = "envs/gcp-poc"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    talos = {
      source  = "siderolabs/talos"
      version = "~> 0.12.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "google" {
  project                     = var.project_id
  region                      = var.region
  impersonate_service_account = var.impersonate_service_account != "" ? var.impersonate_service_account : null
}

provider "talos" {}

# Used offline by data.helm_template inside modules/talos-cluster (no cluster auth needed)
provider "helm" {}

# Live cluster providers used by modules/flux-bootstrap after cluster bootstrap completes
provider "helm" {
  alias = "cluster"

  kubernetes = {
    host                   = module.factory_cluster.kubernetes_client_configuration.host
    cluster_ca_certificate = base64decode(module.factory_cluster.kubernetes_client_configuration.ca_certificate)
    client_certificate     = base64decode(module.factory_cluster.kubernetes_client_configuration.client_certificate)
    client_key             = base64decode(module.factory_cluster.kubernetes_client_configuration.client_key)
  }
}

provider "kubernetes" {
  host                   = module.factory_cluster.kubernetes_client_configuration.host
  cluster_ca_certificate = base64decode(module.factory_cluster.kubernetes_client_configuration.ca_certificate)
  client_certificate     = base64decode(module.factory_cluster.kubernetes_client_configuration.client_certificate)
  client_key             = base64decode(module.factory_cluster.kubernetes_client_configuration.client_key)
}
