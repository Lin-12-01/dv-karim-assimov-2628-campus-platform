# FOUNDATION layer: things that must survive a platform destroy/apply
# (registry with images, backups bucket, secret placeholders, identities, WIF for CI).

locals {
  # Secret PLACEHOLDERS only. Values are set outside Terraform by ops/set-secrets.sh
  # (never in code, never in state). "kubeconfig" is written by the k3s server itself.
  secrets = toset([
    "k3s-token",
    "kubeconfig",
    "mysql-root",
    "mysql-admin",
    "mysql-app-rw",
    "mysql-app-ro",
    "mysql-backup",
    "app-secret-key",
    "grafana-admin",
  ])
  node_readable_secrets = setsubtract(local.secrets, ["kubeconfig"])
}

resource "google_project_service" "apis" {
  for_each = toset([
    "compute.googleapis.com",
    "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "iap.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "storage.googleapis.com",
    "cloudresourcemanager.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

# ---------------- Artifact Registry ----------------
resource "google_artifact_registry_repository" "images" {
  repository_id = "${var.prefix}-images"
  location      = var.region
  format        = "DOCKER"
  description   = "App images, tagged with git SHA and semver (never latest)"

  docker_config {
    immutable_tags = true # a tag (SHA / vX.Y.Z) can never be moved to another image
  }

  cleanup_policy_dry_run = false
  cleanup_policies {
    id     = "delete-untagged"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "1209600s" # 14 days
    }
  }

  depends_on = [google_project_service.apis]
}

# ---------------- Buckets ----------------
resource "google_storage_bucket" "backups" {
  name                        = "${var.prefix}-backups"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.allow_destroy_data

  # Variant backup_retention_days = 7: old backups expire automatically.
  lifecycle_rule {
    condition {
      age = var.backup_retention_days
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_storage_bucket" "files" {
  name                        = "${var.prefix}-files"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.allow_destroy_data

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      days_since_noncurrent_time = 30
    }
    action {
      type = "Delete"
    }
  }
}

# ---------------- Secret Manager placeholders ----------------
resource "google_secret_manager_secret" "s" {
  for_each  = local.secrets
  secret_id = "${var.prefix}-${each.value}"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

# ---------------- Identity of the k3s nodes (no keys anywhere) ----------------
resource "google_service_account" "node" {
  account_id   = "${var.prefix}-node"
  display_name = "k3s nodes (server + agent) of ${var.prefix}"
}

resource "google_project_iam_member" "node" {
  for_each = toset([
    "roles/logging.logWriter",       # Fluent Bit -> Cloud Logging
    "roles/monitoring.metricWriter", # VM / agent metrics
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.node.email}"
}

resource "google_secret_manager_secret_iam_member" "node_read" {
  for_each  = local.node_readable_secrets
  secret_id = google_secret_manager_secret.s[each.value].id
  role      = "roles/secretmanager.secretAccessor" # External Secrets Operator + k3s join token
  member    = "serviceAccount:${google_service_account.node.email}"
}

resource "google_secret_manager_secret_iam_member" "node_kubeconfig" {
  secret_id = google_secret_manager_secret.s["kubeconfig"].id
  role      = "roles/secretmanager.secretVersionAdder" # the server publishes its kubeconfig
  member    = "serviceAccount:${google_service_account.node.email}"
}

resource "google_artifact_registry_repository_iam_member" "node_pull" {
  repository = google_artifact_registry_repository.images.name
  location   = var.region
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.node.email}"
}

resource "google_storage_bucket_iam_member" "node_backups" {
  for_each = toset(["roles/storage.objectCreator", "roles/storage.objectViewer"])
  bucket   = google_storage_bucket.backups.name
  role     = each.value
  member   = "serviceAccount:${google_service_account.node.email}"
}

resource "google_storage_bucket_iam_member" "node_files" {
  for_each = toset([
    "roles/storage.objectAdmin",        # upload / download ticket attachments
    "roles/storage.legacyBucketReader", # storage.buckets.get for the app's /readyz storage check
  ])
  bucket = google_storage_bucket.files.name
  role   = each.value
  member = "serviceAccount:${google_service_account.node.email}"
}

# ---------------- CI identity via Workload Identity Federation (no JSON keys) ----------------
resource "google_service_account" "ci" {
  account_id   = "${var.prefix}-ci"
  display_name = "GitHub Actions CI/CD of ${var.prefix}"
}

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "${var.prefix}-gh"
  display_name              = "GitHub Actions"
  depends_on                = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }
  # Only MY repository can exchange its OIDC token.
  attribute_condition = "assertion.repository == '${var.github_repo}'"
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "ci_wif" {
  service_account_id = google_service_account.ci.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repo}"
}

resource "google_artifact_registry_repository_iam_member" "ci_push" {
  repository = google_artifact_registry_repository.images.name
  location   = var.region
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.ci.email}"
}

resource "google_secret_manager_secret_iam_member" "ci_kubeconfig" {
  secret_id = google_secret_manager_secret.s["kubeconfig"].id
  role      = "roles/secretmanager.secretAccessor" # CD reads the kubeconfig ...
  member    = "serviceAccount:${google_service_account.ci.email}"
}

resource "google_project_iam_member" "ci" {
  for_each = toset([
    "roles/iap.tunnelResourceAccessor", # ... and reaches the k3s API only through an IAP tunnel
    "roles/compute.viewer",             # find the server VM for the tunnel
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.ci.email}"
}

# ---------------- Cloud Logging retention ----------------
# Pod logs (Fluent Bit -> Cloud Logging) land in the _Default bucket. 14 days is enough to
# investigate an incident and compare with last week, and keeps less personal data around
# (ticket titles can contain names). Ingestion stays inside the free 50 GiB/month.
resource "google_logging_project_bucket_config" "default" {
  project        = var.project_id
  location       = "global"
  bucket_id      = "_Default"
  retention_days = 14
}
