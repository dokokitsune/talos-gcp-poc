# Render Cilium CNI manifests offline to inject into Talos v1.14 KubeInlineManifestConfig.
# Talos applies inline manifests once at bootstrap; Flux owns Day-2 upgrades & policies.
data "helm_template" "cilium" {
  name         = "cilium"
  repository   = "https://helm.cilium.io/"
  chart        = "cilium"
  version      = var.cilium_version
  namespace    = "kube-system"
  kube_version = var.kubernetes_version

  values = [
    yamlencode({
      ipam = {
        mode = "kubernetes"
      }
      kubeProxyReplacement = true
      k8sServiceHost       = "localhost"
      k8sServicePort       = 7445
      securityContext = {
        capabilities = {
          ciliumAgent = [
            "CHOWN", "KILL", "NET_ADMIN", "NET_RAW", "IPC_LOCK",
            "SYS_ADMIN", "SYS_RESOURCE", "DAC_OVERRIDE", "FOWNER",
            "SETGID", "SETUID",
          ]
          cleanCiliumState = ["NET_ADMIN", "SYS_ADMIN", "SYS_RESOURCE"]
        }
      }
      cgroup = {
        autoMount = {
          enabled = false
        }
        hostRoot = "/sys/fs/cgroup"
      }
      bpf = {
        hostLegacyRouting = true
      }
      # gVisor's userspace netstack bypasses pod-netns bpf_sock hooks; force per-packet tc LB for ClusterIPs.
      socketLB = {
        hostNamespaceOnly = true
      }
      operator = {
        replicas = 1
      }
    })
  ]
}

# Render kubelet-csr-approver offline alongside Cilium so kubelet serving CSRs are approved
# during initial bootstrap (preventing talos_cluster_health from deadlocking on pending CSRs
# before Flux runs). Flux adopts it for Day-2 upgrades.
data "helm_template" "kubelet_csr_approver" {
  name         = "kubelet-csr-approver"
  repository   = "https://postfinance.github.io/kubelet-csr-approver"
  chart        = "kubelet-csr-approver"
  version      = var.kubelet_csr_approver_version
  namespace    = "kube-system"
  kube_version = var.kubernetes_version

  values = [
    yamlencode({
      replicas             = 1
      providerRegex        = "^${var.cluster_name}-(cp|worker)-[0-9]+$"
      providerIpPrefixes   = [var.subnet_cidr]
      maxExpirationSeconds = "86400"
      bypassDnsResolution  = true
    })
  ]
}

locals {
  cp_tag     = "${var.cluster_name}-cp"
  worker_tag = "${var.cluster_name}-worker"
  node_tag   = "${var.cluster_name}-node"

  # Health-checked Global TCP Proxy Load Balancer endpoint (never tied to a single CP VM)
  api_lb_ip        = google_compute_global_address.api.address
  cluster_endpoint = "https://${local.api_lb_ip}:443"

  cp_zones = distinct([
    for i in range(var.control_plane_count) : var.zones[i % length(var.zones)]
  ])
  worker_zones = distinct([
    for i in range(var.worker_count) : var.zones[i % length(var.zones)]
  ])

  cp_ips              = google_compute_address.cp[*].address
  cp_internal_ips     = google_compute_instance.controlplane[*].network_interface[0].network_ip
  worker_ips          = google_compute_address.worker[*].address
  worker_internal_ips = google_compute_address.worker_internal[*].address

  # --- Talos v1.14 Multi-Document Config Patches ---
  # Talos v1.14 generates dedicated v1alpha1 documents (KubePrismConfig, KubeFlannelCNIConfig,
  # KubeProxyConfig, KubeAPIServerConfig, KubeNodeConfig, etc.). Target those documents directly
  # rather than legacy monolithic fields.

  talos_cert_sans_patch = yamlencode({
    machine = {
      certSANs = distinct(concat([local.api_lb_ip], local.cp_ips))
    }
  })

  disable_flannel_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeFlannelCNIConfig"
    "$patch"   = "delete"
  })

  disable_kube_proxy_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeProxyConfig"
    "$patch"   = "delete"
  })

  kube_prism_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubePrismConfig"
    port       = 7445
  })

  # Enable kubelet serving certificate CSRs so kubelet-csr-approver + metrics-server work with full TLS verification
  kubelet_cert_rotation_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeletConfig"
    extraArgs = {
      "rotate-server-certificates" = "true"
    }
  })

  cilium_inline_manifest_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeInlineManifestConfig"
    name       = "cilium"
    manifest   = data.helm_template.cilium.manifest
  })

  kubelet_csr_approver_inline_manifest_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeInlineManifestConfig"
    name       = "kubelet-csr-approver"
    manifest   = data.helm_template.kubelet_csr_approver.manifest
  })

  kube_apiserver_patch = yamlencode(merge(
    {
      apiVersion    = "v1alpha1"
      kind          = "KubeAPIServerConfig"
      certExtraSANs = distinct(concat([local.api_lb_ip], local.cp_ips))
    },
    var.oidc_issuer_url != "" ? {
      extraArgs = {
        "service-account-issuer"   = var.oidc_issuer_url
        "service-account-jwks-uri" = "${var.oidc_issuer_url}/openid/v1/jwks"
      }
    } : {},
  ))

  cp_allow_scheduling_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeNodeConfig"
    taints     = []
  })

  worker_node_config_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeNodeConfig"
    labels     = var.worker_node_labels
  })

  # gVisor (runsc) requires unprivileged user namespaces for its gofer process;
  # Talos defaults user.max_user_namespaces=0 (causing ENOSPC on sandbox creation).
  # Scoped strictly to worker nodes so control-plane nodes stay hardened.
  worker_gvisor_sysctl_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "SysctlConfig"
    params = {
      "user.max_user_namespaces" = "11255"
    }
  })

  cp_patches = concat(
    [
      local.talos_cert_sans_patch,
      local.disable_flannel_patch,
      local.disable_kube_proxy_patch,
      local.kube_prism_patch,
      local.kubelet_cert_rotation_patch,
      local.cilium_inline_manifest_patch,
      local.kubelet_csr_approver_inline_manifest_patch,
      local.kube_apiserver_patch,
    ],
    var.allow_scheduling_on_control_planes ? [local.cp_allow_scheduling_patch] : [],
    var.extra_controlplane_patches,
  )

  worker_patches = concat(
    [
      local.kube_prism_patch,
      local.kubelet_cert_rotation_patch,
      local.worker_gvisor_sysctl_patch,
    ],
    length(var.worker_node_labels) > 0 ? [local.worker_node_config_patch] : [],
    var.extra_worker_patches,
  )
}

# --- Least-Privilege Node Service Accounts (Split CP vs Worker) ---
# Neither node SA receives project-wide Compute Storage Admin; GCP PD CSI should use a
# dedicated Workload Identity Federation SA scoped strictly to the CSI controller pod.

resource "google_service_account" "controlplane" {
  project      = var.project_id
  account_id   = "${var.cluster_name}-cp"
  display_name = "Talos control plane nodes for ${var.cluster_name}"
}

resource "google_project_iam_member" "controlplane_roles" {
  for_each = toset([
    "roles/artifactregistry.reader",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.controlplane.email}"
}

resource "google_service_account" "worker" {
  project      = var.project_id
  account_id   = "${var.cluster_name}-worker"
  display_name = "Talos worker nodes for ${var.cluster_name}"
}

resource "google_project_iam_member" "worker_roles" {
  for_each = toset([
    "roles/artifactregistry.reader",
  ])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.worker.email}"
}

# --- Firewall Rules ---

resource "google_compute_firewall" "cluster_internal" {
  name    = "${var.cluster_name}-internal"
  project = var.project_id
  network = var.network_name

  source_tags = [local.node_tag]
  target_tags = [local.node_tag]

  allow {
    protocol = "tcp"
  }
  allow {
    protocol = "udp"
  }
  allow {
    protocol = "icmp"
  }
}

# Talos maintenance & gRPC management API (:50000) restricted strictly to admin_cidrs
resource "google_compute_firewall" "admin_talos" {
  name    = "${var.cluster_name}-admin-talos"
  project = var.project_id
  network = var.network_name

  source_ranges = var.admin_cidrs
  target_tags   = [local.node_tag]

  allow {
    protocol = "tcp"
    ports    = ["50000"]
  }
}

# Allow GCP Global External TCP Proxy & Health Check probes to reach kube-apiserver (:6443)
resource "google_compute_firewall" "api_lb" {
  name    = "${var.cluster_name}-api-lb"
  project = var.project_id
  network = var.network_name

  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  target_tags   = [local.cp_tag]

  allow {
    protocol = "tcp"
    ports    = ["6443"]
  }
}

resource "google_compute_firewall" "ingress_https" {
  count = var.expose_ingress ? 1 : 0

  name    = "${var.cluster_name}-ingress"
  project = var.project_id
  network = var.network_name

  source_ranges = ["0.0.0.0/0"]
  target_tags   = [local.worker_tag]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

# --- Static IPs (Global API LB + Control Plane + Stateful Workers) ---

resource "google_compute_global_address" "api" {
  name    = "${var.cluster_name}-api-lb"
  project = var.project_id
}

resource "google_compute_address" "cp" {
  count = var.control_plane_count

  name    = "${var.cluster_name}-cp-${count.index}"
  project = var.project_id
  region  = var.region
}

resource "google_compute_address" "worker" {
  count = var.worker_count

  name    = "${var.cluster_name}-worker-${count.index}"
  project = var.project_id
  region  = var.region
}

resource "google_compute_address" "worker_internal" {
  count = var.worker_count

  name         = "${var.cluster_name}-worker-int-${count.index}"
  project      = var.project_id
  region       = var.region
  address_type = "INTERNAL"
  subnetwork   = var.subnet_id
}

# --- Talos PKI & Machine Configurations ---

resource "talos_machine_secrets" "this" {
  talos_version = var.talos_version
}

data "talos_machine_configuration" "controlplane" {
  cluster_name       = var.cluster_name
  machine_type       = "controlplane"
  cluster_endpoint   = local.cluster_endpoint
  machine_secrets    = talos_machine_secrets.this.machine_secrets
  talos_version      = var.talos_version
  kubernetes_version = var.kubernetes_version
  config_patches     = local.cp_patches
}

data "talos_machine_configuration" "worker" {
  cluster_name       = var.cluster_name
  machine_type       = "worker"
  cluster_endpoint   = local.cluster_endpoint
  machine_secrets    = talos_machine_secrets.this.machine_secrets
  talos_version      = var.talos_version
  kubernetes_version = var.kubernetes_version
  config_patches     = local.worker_patches
}

# --- Control Plane GCE VMs (On-Demand, No Metadata Secrets, Protected from Image Replacement) ---
# IMPORTANT: Do NOT put Talos machine configs in GCE metadata (user-data) because GCE metadata
# is readable over HTTP from the VM. Nodes boot into Talos Maintenance Mode and receive their
# config over TLS (:50000) via talos_machine_configuration_apply.
# Upgrade control plane OS versions in-place via `talosctl upgrade --image <talos_installer_image>`
# after taking an etcd snapshot (`talosctl etcd snapshot`), never by replacing the VM.

resource "google_compute_instance" "controlplane" {
  count = var.control_plane_count

  name           = "${var.cluster_name}-cp-${count.index}"
  project        = var.project_id
  zone           = var.zones[count.index % length(var.zones)]
  machine_type   = var.control_plane_machine_type
  can_ip_forward = true
  tags           = [local.node_tag, local.cp_tag]

  boot_disk {
    initialize_params {
      image = var.talos_image_self_link
      size  = var.control_plane_disk_gb
      type  = var.disk_type
    }
  }

  network_interface {
    subnetwork = var.subnet_id
    nic_type   = "GVNIC"

    access_config {
      nat_ip = google_compute_address.cp[count.index].address
    }
  }

  shielded_instance_config {
    enable_secure_boot          = false
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  service_account {
    email  = google_service_account.controlplane.email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  allow_stopping_for_update = true

  lifecycle {
    ignore_changes = [
      boot_disk[0].initialize_params[0].image,
    ]
  }
}

# --- Health-Checked Global External TCP Proxy Load Balancer for Kubernetes API ---

resource "google_compute_instance_group" "cp" {
  for_each = toset(local.cp_zones)

  name    = "${var.cluster_name}-cp-${each.value}"
  project = var.project_id
  zone    = each.value
  network = var.network_id

  instances = [
    for cp in google_compute_instance.controlplane : cp.self_link
    if cp.zone == each.value
  ]

  named_port {
    name = "tcp6443"
    port = 6443
  }
}

resource "google_compute_health_check" "api" {
  name                = "${var.cluster_name}-api-hc"
  project             = var.project_id
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  tcp_health_check {
    port = 6443
  }
}

resource "google_compute_backend_service" "api" {
  name                  = "${var.cluster_name}-api-be"
  project               = var.project_id
  protocol              = "TCP"
  port_name             = "tcp6443"
  timeout_sec           = 300
  health_checks         = [google_compute_health_check.api.id]
  load_balancing_scheme = "EXTERNAL"

  dynamic "backend" {
    for_each = google_compute_instance_group.cp
    content {
      group                        = backend.value.id
      balancing_mode               = "CONNECTION"
      max_connections_per_instance = 1000
    }
  }
}

resource "google_compute_target_tcp_proxy" "api" {
  name            = "${var.cluster_name}-api-proxy"
  project         = var.project_id
  backend_service = google_compute_backend_service.api.id
}

resource "google_compute_global_forwarding_rule" "api" {
  name                  = "${var.cluster_name}-api-fwd"
  project               = var.project_id
  ip_address            = google_compute_global_address.api.id
  ip_protocol           = "TCP"
  port_range            = "443"
  target                = google_compute_target_tcp_proxy.api.id
  load_balancing_scheme = "EXTERNAL"
}

# --- Auto-Recovering Stateful MIG for Workers (Spot restarts automatically with boot disk intact) ---

resource "google_compute_instance_template" "worker" {
  count = var.worker_count > 0 ? 1 : 0

  name_prefix    = "${var.cluster_name}-worker-"
  project        = var.project_id
  region         = var.region
  machine_type   = var.worker_machine_type
  can_ip_forward = true
  tags           = [local.node_tag, local.worker_tag]

  disk {
    device_name  = "boot"
    source_image = var.talos_image_self_link
    disk_size_gb = var.worker_disk_gb
    disk_type    = var.disk_type
    auto_delete  = true
    boot         = true
  }

  network_interface {
    subnetwork = var.subnet_id
    nic_type   = "GVNIC"

    access_config {}
  }

  scheduling {
    preemptible                 = var.worker_spot
    automatic_restart           = !var.worker_spot
    provisioning_model          = var.worker_spot ? "SPOT" : "STANDARD"
    instance_termination_action = var.worker_spot ? "STOP" : null
  }

  shielded_instance_config {
    enable_secure_boot          = false
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  service_account {
    email  = google_service_account.worker.email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_instance_group_manager" "worker" {
  for_each = toset(local.worker_zones)

  name               = "${var.cluster_name}-workers-${each.value}"
  project            = var.project_id
  zone               = each.value
  base_instance_name = "${var.cluster_name}-worker"

  version {
    instance_template = google_compute_instance_template.worker[0].id
  }

  # Preserve boot disk (and its Talos STATE partition) across Spot preemptions & MIG repairs
  stateful_disk {
    device_name = "boot"
    delete_rule = "ON_PERMANENT_INSTANCE_DELETION"
  }

  update_policy {
    type                           = "OPPORTUNISTIC"
    minimal_action                 = "NONE"
    most_disruptive_allowed_action = "REPLACE"
    max_unavailable_fixed          = 1
  }

  # Instances are explicitly materialized by google_compute_per_instance_config below
  lifecycle {
    ignore_changes = [target_size]
  }
}

resource "google_compute_per_instance_config" "worker" {
  count = var.worker_count

  project                = var.project_id
  zone                   = var.zones[count.index % length(var.zones)]
  instance_group_manager = google_compute_instance_group_manager.worker[var.zones[count.index % length(var.zones)]].name
  name                   = "${var.cluster_name}-worker-${count.index}"

  minimal_action                   = "NONE"
  most_disruptive_allowed_action   = "REPLACE"
  remove_instance_state_on_destroy = true

  preserved_state {
    internal_ip {
      interface_name = "nic0"
      auto_delete    = "ON_PERMANENT_INSTANCE_DELETION"

      ip_address {
        address = google_compute_address.worker_internal[count.index].self_link
      }
    }

    external_ip {
      interface_name = "nic0"
      auto_delete    = "ON_PERMANENT_INSTANCE_DELETION"

      ip_address {
        address = google_compute_address.worker[count.index].self_link
      }
    }
  }
}

# --- Talos Configuration Delivery (:50000 TLS), Bootstrap & Control-Plane Health Gate ---
# On GCE, external IPs are 1:1 NAT'd at the VPC edge and do not live on eth0.
# Always dial the external IP as `endpoint` and pass the internal VPC IP as `node` so `apid`
# handles requests locally (or proxies over internal VPC IPs) instead of hairpinning through NAT.

resource "talos_machine_configuration_apply" "controlplane" {
  count = var.control_plane_count

  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = data.talos_machine_configuration.controlplane.machine_configuration
  node                        = local.cp_internal_ips[count.index]
  endpoint                    = local.cp_ips[count.index]

  depends_on = [
    google_compute_instance.controlplane,
    google_compute_firewall.admin_talos,
    google_compute_global_forwarding_rule.api,
  ]
}

resource "talos_machine_configuration_apply" "worker" {
  count = var.worker_count

  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = data.talos_machine_configuration.worker.machine_configuration
  node                        = local.worker_internal_ips[count.index]
  endpoint                    = local.worker_ips[count.index]

  depends_on = [
    google_compute_per_instance_config.worker,
    google_compute_firewall.admin_talos,
    google_compute_global_forwarding_rule.api,
  ]
}

resource "talos_machine_bootstrap" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.cp_internal_ips[0]
  endpoint             = local.cp_ips[0]

  depends_on = [talos_machine_configuration_apply.controlplane]
}

# Wait for control plane and worker nodes (including Cilium CNI readiness) before issuing
# kubeconfig and running downstream Kubernetes/Flux bootstrap jobs.
data "talos_cluster_health" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  endpoints            = local.cp_ips
  control_plane_nodes  = local.cp_internal_ips
  worker_nodes         = local.worker_internal_ips

  timeouts = {
    read = "5m"
  }

  depends_on = [
    talos_machine_bootstrap.this,
    talos_machine_configuration_apply.worker,
    google_compute_global_forwarding_rule.api,
  ]
}

resource "talos_cluster_kubeconfig" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.cp_internal_ips[0]
  endpoint             = local.cp_ips[0]

  depends_on = [talos_machine_bootstrap.this]
}

data "talos_client_configuration" "this" {
  cluster_name         = var.cluster_name
  client_configuration = talos_machine_secrets.this.client_configuration
  endpoints            = local.cp_ips
  nodes                = concat(local.cp_internal_ips, local.worker_internal_ips)
}
