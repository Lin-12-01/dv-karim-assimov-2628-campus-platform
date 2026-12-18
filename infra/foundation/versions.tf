terraform {
  required_version = ">= 1.6"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.30"
    }
  }
  # Remote state (created by infra/bootstrap-state.sh). Backend blocks can't use variables.
  backend "gcs" {
    bucket = "dv-karim-assimov-2628-tfstate"
    prefix = "foundation"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  default_labels = {
    project    = var.prefix
    managed-by = "terraform"
    layer      = "foundation"
  }
}
