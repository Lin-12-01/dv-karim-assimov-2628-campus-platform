output "registry" {
  description = "Docker registry path for images."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}

output "backups_bucket" {
  description = "Bucket for MySQL backups (lifecycle: delete after backup_retention_days)."
  value       = google_storage_bucket.backups.name
}

output "files_bucket" {
  description = "Bucket for ticket attachments."
  value       = google_storage_bucket.files.name
}

output "node_service_account" {
  description = "Service account attached to the k3s VMs."
  value       = google_service_account.node.email
}

output "ci_service_account" {
  description = "Service account GitHub Actions impersonates via WIF (GitHub variable GCP_CI_SA)."
  value       = google_service_account.ci.email
}

output "wif_provider" {
  description = "Workload Identity provider resource name (GitHub variable GCP_WIF_PROVIDER)."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "secret_ids" {
  description = "Secret Manager placeholders (values set by ops/set-secrets.sh)."
  value       = sort([for s in google_secret_manager_secret.s : s.secret_id])
}
