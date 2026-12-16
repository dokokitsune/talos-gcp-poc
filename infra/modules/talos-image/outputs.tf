output "image_self_link" {
  description = "GCE custom image self_link for booting Talos VMs"
  value       = terraform_data.talos_image.output.self_link
}

output "image_name" {
  description = "GCE custom image name"
  value       = terraform_data.talos_image.output.name
}

output "schematic_id" {
  description = "Talos Image Factory schematic ID"
  value       = talos_image_factory_schematic.this.id
}

output "installer_image" {
  description = "Talos Image Factory installer image URL (preserves extensions on OS upgrades)"
  value       = data.talos_image_factory_urls.this.urls.installer
}

output "talos_version" {
  description = "Talos Linux version of this image"
  value       = var.talos_version
}

output "architecture" {
  description = "CPU architecture of this image"
  value       = var.architecture
}
