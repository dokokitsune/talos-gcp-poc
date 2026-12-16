variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "image_bucket_name" {
  type        = string
  description = "GCS bucket name used to stage the Talos raw disk tarball"
}

# --- Talos Image Customization ---

variable "talos_version" {
  type        = string
  description = "Talos Linux release version (e.g., v1.14.8)"
  default     = "v1.14.8"
}

variable "platform" {
  type        = string
  description = "Talos Image Factory target platform"
  default     = "gcp"
}

variable "architecture" {
  type        = string
  description = "Target CPU architecture: arm64 or amd64"
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "amd64"], var.architecture)
    error_message = "architecture must be either \"arm64\" or \"amd64\"."
  }
}

variable "bootloader" {
  type        = string
  description = "Talos bootloader mode: sd-boot (UEFI only), auto, grub, or dual-boot"
  default     = "sd-boot"

  validation {
    condition     = contains(["auto", "sd-boot", "grub", "dual-boot"], var.bootloader)
    error_message = "bootloader must be one of: auto, sd-boot, grub, dual-boot."
  }
}

variable "system_extensions" {
  type        = list(string)
  description = "Official Talos Image Factory system extensions baked into the image"
  default = [
    "siderolabs/gvisor",
    "siderolabs/binfmt-misc",
  ]
}

variable "extra_kernel_args" {
  type        = list(string)
  description = "Extra kernel arguments baked into the Talos UKI / boot image"
  default     = []
}

variable "guest_os_features" {
  type        = list(string)
  description = "GCE guest OS features enabled on the registered Talos custom image"
  default = [
    "VIRTIO_SCSI_MULTIQUEUE",
    "UEFI_COMPATIBLE",
    "GVNIC",
  ]
}
