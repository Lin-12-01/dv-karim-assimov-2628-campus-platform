output "ingress_ip" {
  description = "Public IP of the k3s server (Traefik ingress, ports 80/443 only)."
  value       = google_compute_address.ingress.address
}

output "app_url" {
  description = "App URL (sslip.io resolves NAME.<ip>.sslip.io to the IP, no domain needed)."
  value       = "http://tickets.${google_compute_address.ingress.address}.sslip.io"
}

output "grafana_url" {
  description = "Grafana URL (added in the monitoring step)."
  value       = "http://grafana.${google_compute_address.ingress.address}.sslip.io"
}

output "subnets" {
  description = "Subnets carved from the variant vpc_cidr."
  value = {
    public  = google_compute_subnetwork.public.ip_cidr_range
    private = google_compute_subnetwork.private.ip_cidr_range
  }
}

output "nodes" {
  description = "Internal IPs of the k3s nodes."
  value = {
    server = local.server_ip
    agent  = local.agent_ip
  }
}

output "ssh_server" {
  description = "SSH to the server through IAP (no public SSH)."
  value       = "gcloud compute ssh ${google_compute_instance.server.name} --zone ${var.zone} --tunnel-through-iap"
}

output "ssh_agent" {
  description = "SSH to the agent through IAP."
  value       = "gcloud compute ssh ${google_compute_instance.agent.name} --zone ${var.zone} --tunnel-through-iap"
}
