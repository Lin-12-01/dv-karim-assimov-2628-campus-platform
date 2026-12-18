# PLATFORM layer: network + 2 VMs running k3s (server in the public subnet, agent in the private one).
# This is the layer we destroy and re-apply to prove reproducibility.

locals {
  f              = data.terraform_remote_state.foundation.outputs
  public_cidr    = cidrsubnet(var.vpc_cidr, 8, 1) # 10.181.1.0/24
  private_cidr   = cidrsubnet(var.vpc_cidr, 8, 2) # 10.181.2.0/24
  server_ip      = cidrhost(local.public_cidr, 10)
  agent_ip       = cidrhost(local.private_cidr, 10)
  registry_host  = "${var.region}-docker.pkg.dev"
  iap_range      = "35.235.240.0/20" # Google IAP TCP forwarding
  node_tags      = ["${var.prefix}-node"]
  server_tag     = "${var.prefix}-server"
  agent_tag      = "${var.prefix}-agent"
  token_secret   = "${var.prefix}-k3s-token"
  kubecfg_secret = "${var.prefix}-kubeconfig"
}

# ---------------- VPC ----------------
resource "google_compute_network" "vpc" {
  name                    = "${var.prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "public" {
  name                     = "${var.prefix}-public"
  ip_cidr_range            = local.public_cidr
  region                   = var.region
  network                  = google_compute_network.vpc.id
  private_ip_google_access = true
  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_subnetwork" "private" {
  name                     = "${var.prefix}-private"
  ip_cidr_range            = local.private_cidr
  region                   = var.region
  network                  = google_compute_network.vpc.id
  private_ip_google_access = true # Secret Manager / Artifact Registry / Logging without internet
  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Private subnet reaches the internet (k3s download, OS updates) only outbound, via NAT.
resource "google_compute_router" "router" {
  name    = "${var.prefix}-router"
  region  = var.region
  network = google_compute_network.vpc.id
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.prefix}-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"
  subnetwork {
    name                    = google_compute_subnetwork.private.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# ---------------- Firewall (least privilege) ----------------
# Only the ingress (Traefik on the server) is reachable from the internet, on 80/443.
resource "google_compute_firewall" "web" {
  name          = "${var.prefix}-allow-web"
  network       = google_compute_network.vpc.id
  direction     = "INGRESS"
  priority      = 1000
  source_ranges = ["0.0.0.0/0"]
  target_tags   = [local.server_tag]
  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
  log_config {
    metadata = "EXCLUDE_ALL_METADATA"
  }
}

# Admin access: SSH and the k3s API (kubectl, CD) ONLY through Google IAP — no public SSH/6443.
resource "google_compute_firewall" "iap" {
  name          = "${var.prefix}-allow-iap"
  network       = google_compute_network.vpc.id
  direction     = "INGRESS"
  priority      = 1000
  source_ranges = [local.iap_range]
  target_tags   = local.node_tags
  allow {
    protocol = "tcp"
    ports    = ["22", "6443"]
  }
}

# Node <-> node traffic needed by k3s: API, kubelet, flannel VXLAN, node-exporter.
resource "google_compute_firewall" "k3s_internal" {
  name        = "${var.prefix}-allow-k3s-internal"
  network     = google_compute_network.vpc.id
  direction   = "INGRESS"
  priority    = 1000
  source_tags = local.node_tags
  target_tags = local.node_tags
  allow {
    protocol = "tcp"
    ports    = ["6443", "10250", "9100"]
  }
  allow {
    protocol = "udp"
    ports    = ["8472"]
  }
}

# Everything else is denied explicitly and logged (MySQL 3306 is never opened).
resource "google_compute_firewall" "deny_all" {
  name          = "${var.prefix}-deny-all-ingress"
  network       = google_compute_network.vpc.id
  direction     = "INGRESS"
  priority      = 65000
  source_ranges = ["0.0.0.0/0"]
  deny {
    protocol = "all"
  }
  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

# ---------------- Addresses ----------------
resource "google_compute_address" "ingress" {
  name   = "${var.prefix}-ingress-ip"
  region = var.region
}

resource "google_compute_address" "server_internal" {
  name         = "${var.prefix}-server-ip"
  region       = var.region
  subnetwork   = google_compute_subnetwork.public.id
  address_type = "INTERNAL"
  address      = local.server_ip
}

resource "google_compute_address" "agent_internal" {
  name         = "${var.prefix}-agent-ip"
  region       = var.region
  subnetwork   = google_compute_subnetwork.private.id
  address_type = "INTERNAL"
  address      = local.agent_ip
}

# ---------------- VMs ----------------
data "google_compute_image" "ubuntu" {
  family  = "ubuntu-2404-lts-amd64"
  project = "ubuntu-os-cloud"
}

resource "google_compute_instance" "server" {
  name                      = "${var.prefix}-k3s-server"
  machine_type              = var.server_machine_type
  zone                      = var.zone
  tags                      = concat(local.node_tags, [local.server_tag])
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = data.google_compute_image.ubuntu.self_link
      size  = 30
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.public.id
    network_ip = google_compute_address.server_internal.address
    access_config {
      nat_ip = google_compute_address.ingress.address # the ONE public entry point (80/443 only)
    }
  }

  service_account {
    email  = local.f.node_service_account
    scopes = ["cloud-platform"] # permissions come from IAM roles, not scopes
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    startup-script = templatefile("${path.module}/templates/k3s-server.sh.tftpl", {
      project_id        = var.project_id
      token_secret      = local.token_secret
      kubeconfig_secret = local.kubecfg_secret
      registry_host     = local.registry_host
      app_namespace     = var.app_namespace
      node_ip           = local.server_ip
      public_ip         = google_compute_address.ingress.address
    })
  }
}

resource "google_compute_instance" "agent" {
  name                      = "${var.prefix}-k3s-agent"
  machine_type              = var.agent_machine_type
  zone                      = var.zone
  tags                      = concat(local.node_tags, [local.agent_tag])
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = data.google_compute_image.ubuntu.self_link
      size  = 30
      type  = "pd-balanced"
    }
  }

  # Private subnet, no external IP: MySQL runs here and is unreachable from the internet.
  network_interface {
    subnetwork = google_compute_subnetwork.private.id
    network_ip = google_compute_address.agent_internal.address
  }

  service_account {
    email  = local.f.node_service_account
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    startup-script = templatefile("${path.module}/templates/k3s-agent.sh.tftpl", {
      project_id   = var.project_id
      token_secret = local.token_secret
      server_ip    = local.server_ip
      node_ip      = local.agent_ip
    })
  }

  depends_on = [google_compute_instance.server, google_compute_router_nat.nat]
}
