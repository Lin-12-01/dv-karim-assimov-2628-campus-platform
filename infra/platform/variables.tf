# Variant dv-karim-assimov-2628 values are the defaults (no secrets here, so no *.tfvars).

variable "project_id" {
  description = "GCP project ID."
  type        = string
  default     = "dv-karim-assimov-2628"
}

variable "prefix" {
  description = "Variant resource_prefix."
  type        = string
  default     = "dv-karim-assimov-2628"
}

variable "region" {
  description = "GCP region."
  type        = string
  default     = "europe-west1"
}

variable "zone" {
  description = "Zone for the k3s VMs."
  type        = string
  default     = "europe-west1-b"
}

variable "vpc_cidr" {
  description = "Variant vpc_cidr. Subnets are carved out of it with cidrsubnet()."
  type        = string
  default     = "10.181.0.0/16"
}

variable "server_machine_type" {
  description = "k3s server (control plane + ingress + monitoring)."
  type        = string
  default     = "e2-standard-2"
}

variable "agent_machine_type" {
  description = "k3s agent (private subnet: MySQL + app replicas)."
  type        = string
  default     = "e2-medium"
}

variable "app_namespace" {
  description = "Kubernetes namespace of the app (gets the Artifact Registry pull secret)."
  type        = string
  default     = "helpdesk"
}
