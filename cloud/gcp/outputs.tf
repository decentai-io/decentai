output "address" {
  description = "Where people reach DecentAI, once the deployment is made"
  value       = "https://${var.domain}"
}

output "machine_ip" {
  description = "The machine's public address"
  value       = google_compute_address.machine.address
}

output "point_the_domain" {
  description = "What your DNS holds, before the deployment is made"
  value       = var.dns_zone == "" ? "An A record: ${var.domain} pointing at ${google_compute_address.machine.address}" : "Nothing: the zone ${var.dns_zone} holds it"
}

output "connect" {
  description = "A shell on the machine, through IAP"
  value       = "gcloud compute ssh ${google_compute_instance.machine.name} --zone ${var.zone} --project ${var.project_id} --tunnel-through-iap"
}

output "make_the_deployment" {
  description = "On the machine, a few minutes after it is made: makes the deployment, gives the root user's code, and hands you the roots' private keys, encrypted under a passphrase you type"
  value       = "cd ~ && sudo decentai install --domain ${var.domain} --email ${var.email}"
}

output "store" {
  description = "Where the workers start from, filled by the machine once the deployment is made"
  value       = local.store
}
