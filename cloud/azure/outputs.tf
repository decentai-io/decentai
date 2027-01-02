output "address" {
  description = "Where people reach DecentAI, once the deployment is made"
  value       = "https://${var.domain}"
}

output "point_the_domain" {
  description = "What your DNS holds, before the deployment is made"
  value       = var.dns_zone == null ? "An A record: ${var.domain} pointing at ${azurerm_public_ip.web.ip_address}" : "Nothing to do: the zone holds it"
}

output "connect" {
  description = "A shell on one of the main machines, with your SSH key"
  value = join("", ["ssh azureuser@$(az vmss list-instance-public-ips --subscription ${var.subscription_id} --resource-group ${azurerm_resource_group.this.name} ",
  "--name ${var.name}-main --query '[0].ipAddress' --output tsv)"])
}

output "make_the_deployment" {
  description = "On that machine, a few minutes after it is made: makes the deployment, gives the root user's code, and hands you the roots' private keys, encrypted under a passphrase that you type"
  value       = "sudo decentai-deploy"
}

output "store" {
  description = "Where the machines start from: two Key Vaults, the main machines' and the workers'"
  value       = values(local.vaults)
}
