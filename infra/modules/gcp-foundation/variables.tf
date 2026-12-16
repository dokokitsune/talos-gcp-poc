variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "region" {
  type        = string
  description = "Primary GCP region"
  default     = "us-central1"
}

variable "name_prefix" {
  type        = string
  description = "Prefix applied to shared GCP resources"
  default     = "factory"
}

variable "subnet_cidr" {
  type        = string
  description = "Primary IPv4 CIDR block for the regional subnet"
  default     = "10.10.0.0/20"
}

variable "force_destroy_buckets" {
  type        = bool
  description = "Allow OpenTofu to destroy non-empty GCS buckets (convenient for POCs)"
  default     = true
}
