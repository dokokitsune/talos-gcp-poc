locals {
  schematic_short   = substr(talos_image_factory_schematic.this.id, 0, 8)
  image_object_name = "talos-${var.talos_version}-${var.architecture}-${local.schematic_short}.raw.tar.gz"
  gce_image_name    = replace("talos-${var.talos_version}-${var.architecture}-${local.schematic_short}", ".", "-")
  gcp_architecture  = var.architecture == "arm64" ? "ARM64" : "X86_64"

  schematic_customization = merge(
    {
      bootloader = var.bootloader
      systemExtensions = {
        officialExtensions = var.system_extensions
      }
    },
    length(var.extra_kernel_args) > 0 ? {
      extraKernelArgs = var.extra_kernel_args
    } : {},
  )
}

resource "talos_image_factory_schematic" "this" {
  schematic = yamlencode({
    customization = local.schematic_customization
  })
}

data "talos_image_factory_urls" "this" {
  talos_version = var.talos_version
  schematic_id  = talos_image_factory_schematic.this.id
  platform      = var.platform
  architecture  = var.architecture
}

# GCE requires raw_disk.source to live in GCS.
# Download locally, verify gzip/tar integrity, and upload via non-streaming CRC32C-checked copy
# so an interrupted transfer can never leave a partial/corrupt archive cached in GCS.
resource "terraform_data" "stage_talos_image" {
  triggers_replace = {
    disk_image_url = data.talos_image_factory_urls.this.urls.disk_image
    bucket         = var.image_bucket_name
    object_name    = local.image_object_name
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-euo", "pipefail", "-c"]
    command     = <<-EOT
      TARGET="gs://${var.image_bucket_name}/${local.image_object_name}"
      if gcloud storage ls "$TARGET" >/dev/null 2>&1; then
        echo "Talos image already staged at $TARGET."
        exit 0
      fi

      TMP_DIR="$(mktemp -d)"
      trap 'rm -rf "$TMP_DIR"' EXIT
      ARCHIVE="$TMP_DIR/talos.raw.tar.gz"

      echo "Downloading Talos image from Image Factory..."
      curl -fsSL --retry 3 --retry-delay 2 -o "$ARCHIVE" "${data.talos_image_factory_urls.this.urls.disk_image}"

      echo "Verifying archive integrity..."
      test -s "$ARCHIVE"
      gzip -t "$ARCHIVE"
      tar -tzf "$ARCHIVE" >/dev/null

      echo "Uploading verified archive to $TARGET..."
      gcloud storage cp "$ARCHIVE" "$TARGET"
    EOT
  }
}

# hashicorp/google's google_compute_image resource does not expose the GCE
# `architecture` field (required for ARM64 / t2a & c4a instances; omitting it
# defaults to X86_64 and fails at VM boot). Register the image via gcloud so
# `--architecture` is set explicitly while preserving Terraform lifecycle tracking.
resource "terraform_data" "talos_image" {
  input = {
    name         = local.gce_image_name
    project      = var.project_id
    architecture = local.gcp_architecture
    self_link    = "https://www.googleapis.com/compute/v1/projects/${var.project_id}/global/images/${local.gce_image_name}"
  }

  triggers_replace = {
    image_name        = local.gce_image_name
    project_id        = var.project_id
    architecture      = local.gcp_architecture
    guest_os_features = join(",", sort(var.guest_os_features))
    stage_id          = terraform_data.stage_talos_image.id
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-euo", "pipefail", "-c"]
    command     = <<-EOT
      IMAGE_NAME="${local.gce_image_name}"
      PROJECT_ID="${var.project_id}"
      EXPECTED_ARCH="${local.gcp_architecture}"

      if EXISTING_ARCH="$(gcloud compute images describe "$IMAGE_NAME" --project="$PROJECT_ID" --format='value(architecture)' 2>/dev/null)"; then
        if [[ "$EXISTING_ARCH" == "$EXPECTED_ARCH" ]]; then
          echo "GCE image $IMAGE_NAME ($EXISTING_ARCH) already exists."
          exit 0
        fi
        echo "Replacing GCE image $IMAGE_NAME (found arch '$EXISTING_ARCH', expected '$EXPECTED_ARCH')..."
        gcloud compute images delete "$IMAGE_NAME" --project="$PROJECT_ID" --quiet
      fi

      ARGS=(
        compute images create "$IMAGE_NAME"
        --project="$PROJECT_ID"
        --source-uri="gs://${var.image_bucket_name}/${local.image_object_name}"
        --architecture="$EXPECTED_ARCH"
        --description="Talos Linux ${var.talos_version} (${var.architecture}) schematic ${talos_image_factory_schematic.this.id}"
        --quiet
      )
      FEATURES="${join(",", var.guest_os_features)}"
      if [[ -n "$FEATURES" ]]; then
        ARGS+=(--guest-os-features="$FEATURES")
      fi

      echo "Registering GCE image $IMAGE_NAME ($EXPECTED_ARCH)..."
      gcloud "$${ARGS[@]}"
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["bash", "-euo", "pipefail", "-c"]
    command     = <<-EOT
      if gcloud compute images describe "${self.input.name}" --project="${self.input.project}" >/dev/null 2>&1; then
        gcloud compute images delete "${self.input.name}" --project="${self.input.project}" --quiet
      fi
    EOT
  }

  depends_on = [terraform_data.stage_talos_image]
}
