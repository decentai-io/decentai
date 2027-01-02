output "address" {
  description = "Where people reach DecentAI, once the deployment is made"
  value       = "https://${var.domain}"
}

output "point_the_domain" {
  description = "What your DNS holds, before the deployment is made"
  value       = var.dns_zone == "" ? "An A record: ${var.domain} pointing at ${google_compute_address.web.address}" : "Nothing to do: the zone holds it"
}

output "connect" {
  description = "A shell on one of the main machines, through IAP"
  value = join("", ["gcloud compute ssh --project ${var.project_id} --tunnel-through-iap $(gcloud compute instance-groups managed list-instances ",
  "${var.name}-main --project ${var.project_id} --region ${var.region} --limit 1 --format 'value(instance)')"])
}

output "make_the_deployment" {
  description = "On that machine, a few minutes after it is made: makes the deployment, gives the root user's code, and hands you the roots' private keys, encrypted under a passphrase that you type"
  value       = "sudo decentai-deploy"
}

output "store" {
  description = "Where the machines start from, in Secret Manager: the start of each secret's name"
  value       = "${var.name}-"
}
