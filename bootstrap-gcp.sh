#!/usr/bin/env bash
set -euo pipefail

# Minimal GCP bootstrap:
#   1. Enables only the APIs needed for OpenTofu auth, state, and API/IAM management
#   2. Creates the GCS bucket for OpenTofu remote state
#   3. Creates the tf-worker Service Account and grants keyless impersonation
#
# Everything else (VPC, buckets, KMS, Artifact Registry, Talos, etc.) is managed by OpenTofu.
#
# Prerequisites:
#   - Existing GCP project with billing already linked
#   - cp .env.example .env && edit .env
#   - nix develop && gcloud auth login

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${SCRIPT_DIR}/.env" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "${SCRIPT_DIR}/.env"
  set +a
fi

: "${PROJECT_ID:?Set PROJECT_ID in .env}"
: "${REGION:=us-central1}"
YOUR_EMAIL="${YOUR_EMAIL:-$(gcloud config get-value account 2>/dev/null || true)}"
: "${YOUR_EMAIL:?Run 'gcloud auth login' or set YOUR_EMAIL in .env}"

if [[ "$YOUR_EMAIL" == *.gserviceaccount.com ]]; then
  CALLER_MEMBER="serviceAccount:${YOUR_EMAIL}"
else
  CALLER_MEMBER="user:${YOUR_EMAIL}"
fi

STATE_BUCKET="${PROJECT_ID}-tfstate"
TF_SA_NAME="tf-worker"
TF_SA="${TF_SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud config set project "$PROJECT_ID" --quiet

echo "==> Enabling bootstrap APIs..."
gcloud services enable \
  cloudresourcemanager.googleapis.com \
  serviceusage.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  storage.googleapis.com

PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
: "${PROJECT_NUMBER:?Failed to resolve project number for ${PROJECT_ID}}"

echo "==> Ensuring OpenTofu state bucket exists: gs://${STATE_BUCKET}"
if BUCKET_PROJECT_NUMBER="$(gcloud storage buckets describe "gs://${STATE_BUCKET}" --raw --format='value(projectNumber)' 2>/dev/null)"; then
  if [[ "$BUCKET_PROJECT_NUMBER" != "$PROJECT_NUMBER" ]]; then
    echo "ERROR: Bucket gs://${STATE_BUCKET} belongs to project number '${BUCKET_PROJECT_NUMBER}', expected '${PROJECT_NUMBER}' (${PROJECT_ID})." >&2
    exit 1
  fi
  echo "    Already exists in project ${PROJECT_ID}."
else
  gcloud storage buckets create "gs://${STATE_BUCKET}" \
    --project="$PROJECT_ID" \
    --location="$REGION" \
    --uniform-bucket-level-access
fi
gcloud storage buckets update "gs://${STATE_BUCKET}" \
  --versioning \
  --uniform-bucket-level-access

echo "==> Ensuring tf-worker Service Account exists: ${TF_SA}"
if ! gcloud iam service-accounts describe "$TF_SA" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$TF_SA_NAME" \
    --display-name="OpenTofu Worker"
else
  echo "    Already exists."
fi

retry() {
  local attempts=$1
  local delay=$2
  local pattern=$3
  shift 3
  local i err
  for ((i = 1; i <= attempts; i++)); do
    if err="$("$@" 2>&1)"; then
      return 0
    fi
    if ((i < attempts)) && [[ "$err" =~ $pattern ]]; then
      echo "    Waiting for GCP IAM propagation (attempt ${i}/${attempts})..." >&2
      sleep "$delay"
    else
      printf '%s\n' "$err" >&2
      return 1
    fi
  done
}

echo "==> Binding IAM roles to ${TF_SA}..."
ROLES=(
  roles/editor
  roles/resourcemanager.projectIamAdmin
  roles/serviceusage.serviceUsageAdmin
  roles/iam.serviceAccountAdmin
  roles/iam.workloadIdentityPoolAdmin
  roles/cloudkms.admin
  roles/secretmanager.admin
  roles/artifactregistry.admin
)
for role in "${ROLES[@]}"; do
  retry 12 5 'does not exist|Concurrent policy changes|ABORTED|UNAVAILABLE' \
    gcloud projects add-iam-policy-binding "$PROJECT_ID" \
      --member="serviceAccount:${TF_SA}" \
      --role="$role" \
      --condition=None \
      --quiet
done

echo "==> Granting ${CALLER_MEMBER} permission to impersonate ${TF_SA}..."
retry 6 5 'does not exist|NOT_FOUND|Concurrent policy changes|ABORTED|UNAVAILABLE' \
  gcloud iam service-accounts add-iam-policy-binding "$TF_SA" \
    --member="$CALLER_MEMBER" \
    --role="roles/iam.serviceAccountTokenCreator" \
    --quiet

echo "==> Configuring local ADC quota project..."
if ! gcloud auth application-default print-access-token >/dev/null 2>&1; then
  gcloud auth application-default login
fi
gcloud auth application-default set-quota-project "$PROJECT_ID"

verify_adc_impersonation() {
  local adc_token resp http_code
  adc_token="$(gcloud auth application-default print-access-token)" || return 1
  resp="$(curl -sS -w '\n%{http_code}' -X POST \
    -H "Authorization: Bearer ${adc_token}" \
    -H "x-goog-user-project: ${PROJECT_ID}" \
    -H "Content-Type: application/json" \
    -d '{"scope":["https://www.googleapis.com/auth/cloud-platform"]}' \
    "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${TF_SA}:generateAccessToken")" || return 1
  http_code="${resp##*$'\n'}"
  if [[ "$http_code" != "200" ]]; then
    printf '%s\n' "${resp%$'\n'*}" >&2
    return 1
  fi
}

echo "==> Verifying ADC impersonation..."
retry 12 5 'PERMISSION_DENIED|does not exist|NOT_FOUND|UNAVAILABLE' verify_adc_impersonation

echo ""
echo "Ready!"
echo "  State Bucket: gs://${STATE_BUCKET}"
echo "  TF Worker SA: ${TF_SA}"
