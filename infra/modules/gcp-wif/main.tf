locals {
  oidc_discovery_document = jsonencode({
    issuer                                = var.oidc_issuer_url
    jwks_uri                              = "${var.oidc_issuer_url}/openid/v1/jwks"
    response_types_supported              = ["id_token"]
    subject_types_supported               = ["public"]
    id_token_signing_alg_values_supported = ["RS256"]
  })

  eso_k8s_subject = "system:serviceaccount:${var.eso_namespace}:${var.eso_service_account_name}"
}

# Publish the OIDC discovery document pointing Google STS at the public GCS JWKS URI.
resource "google_storage_bucket_object" "oidc_discovery" {
  name          = ".well-known/openid-configuration"
  bucket        = var.oidc_bucket_name
  content       = local.oidc_discovery_document
  content_type  = "application/json"
  cache_control = "public, max-age=300"
}

# Read the cluster's live /openid/v1/jwks from kube-apiserver and publish it to the OIDC GCS bucket.
# Re-runs automatically whenever the cluster is recreated (new kubeconfig / signing key).
resource "terraform_data" "publish_oidc_jwks" {
  triggers_replace = {
    bucket           = var.oidc_bucket_name
    cluster_endpoint = var.cluster_endpoint
    kubeconfig_hash  = sha256(var.kubeconfig_raw)
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-euo", "pipefail", "-c"]
    environment = {
      KUBECONFIG_CONTENT = var.kubeconfig_raw
    }
    command = <<-EOT
      TMP_DIR="$(mktemp -d)"
      trap 'rm -rf "$TMP_DIR"' EXIT

      KUBECONFIG_FILE="$TMP_DIR/kubeconfig"
      JWKS_FILE="$TMP_DIR/jwks.json"
      printf '%s' "$KUBECONFIG_CONTENT" > "$KUBECONFIG_FILE"
      chmod 600 "$KUBECONFIG_FILE"

      echo "Fetching /openid/v1/jwks from kube-apiserver..."
      for attempt in $(seq 1 30); do
        if kubectl --kubeconfig="$KUBECONFIG_FILE" get --raw /openid/v1/jwks > "$JWKS_FILE" 2>/dev/null \
          && grep -q '"keys"' "$JWKS_FILE"; then
          break
        fi
        if [[ "$attempt" -eq 30 ]]; then
          echo "ERROR: Timed out fetching /openid/v1/jwks from kube-apiserver." >&2
          exit 1
        fi
        echo "  waiting for kube-apiserver ($${attempt}/30)..."
        sleep 5
      done

      echo "Uploading JWKS to gs://${var.oidc_bucket_name}/openid/v1/jwks..."
      gcloud storage cp "$JWKS_FILE" "gs://${var.oidc_bucket_name}/openid/v1/jwks" \
        --content-type="application/json" \
        --cache-control="public, max-age=300"
    EOT
  }

  depends_on = [google_storage_bucket_object.oidc_discovery]
}

# Register the Talos cluster's OIDC issuer in the Workload Identity Pool.
resource "google_iam_workload_identity_pool_provider" "k8s" {
  project                            = var.project_id
  workload_identity_pool_id          = var.workload_identity_pool_id
  workload_identity_pool_provider_id = var.cluster_name
  display_name                       = "${var.cluster_name} Talos OIDC"
  description                        = "OIDC provider for self-managed Talos cluster ${var.cluster_name}"

  attribute_mapping = {
    "google.subject" = "assertion.sub"
  }

  oidc {
    issuer_uri = var.oidc_issuer_url
  }

  depends_on = [terraform_data.publish_oidc_jwks]
}

# Least-privilege GCP Service Account impersonated by External Secrets Operator via WIF.
resource "google_service_account" "external_secrets" {
  project      = var.project_id
  account_id   = "${var.name_prefix}-external-secrets"
  display_name = "External Secrets Operator for ${var.name_prefix}"
}

resource "google_service_account_iam_member" "external_secrets_wif" {
  service_account_id = google_service_account.external_secrets.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${var.workload_identity_pool_name}/subject/${local.eso_k8s_subject}"

  depends_on = [google_iam_workload_identity_pool_provider.k8s]
}

resource "google_project_iam_member" "external_secrets_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.external_secrets.email}"
}
