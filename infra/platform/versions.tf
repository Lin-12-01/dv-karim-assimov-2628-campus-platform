terraform {
  required_version = ">= 1.6"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.30"
    }
  }
  backend "gcs" {
    bucket = "dv-karim-assimov-2628-tfstate"
    prefix = "platform"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
  default_labels = {
    project    = var.prefix
    managed-by = "terraform"
    layer      = "platform"
  }
}

# Names/identities created by the foundation layer.
data "terraform_remote_state" "foundation" {
  backend = "gcs"
  config = {
    bucket = "dv-karim-assimov-2628-tfstate"
    prefix = "foundation"
  }
}
