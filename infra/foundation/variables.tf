# Variant dv-karim-assimov-2628 values are the defaults, so no *.tfvars file is needed (nothing secret here).

variable "project_id" {
  description = "GCP project ID."
  type        = string
  default     = "dv-karim-assimov-2628"
}

variable "prefix" {
  description = "Variant resource_prefix: the start of every resource name."
  type        = string
  default     = "dv-karim-assimov-2628"
}

variable "region" {
  description = "GCP region for regional resources."
  type        = string
  default     = "europe-west1"
}

variable "github_repo" {
  description = "owner/repo allowed to use Workload Identity Federation."
  type        = string
  default     = "Lin-12-01/dv-karim-assimov-2628-campus-platform"
}

variable "backup_retention_days" {
  description = "Variant backup_retention_days: lifecycle rule deletes backups older than this."
  type        = number
  default     = 7
}

variable "allow_destroy_data" {
  description = "Allow `terraform destroy` to delete non-empty buckets (set true only for the final teardown)."
  type        = bool
  default     = false
}
