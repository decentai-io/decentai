output "address" {
  description = "Where people reach DecentAI, once the deployment is made"
  value       = "https://${var.domain}"
}

output "point_the_domain" {
  description = "What your DNS holds, before the deployment is made"
  value       = var.dns_zone == "" ? "Two A records: ${var.domain} pointing at ${join(" and at ", aws_eip.web[*].public_ip)}" : "Nothing to do: the zone holds it"
}

output "connect" {
  description = "A shell on one of the main machines, through Session Manager"
  value = join("", ["aws ssm start-session --region ${var.region} --target $(aws autoscaling describe-auto-scaling-groups ",
  "--region ${var.region} --auto-scaling-group-names ${var.name}-main --query 'AutoScalingGroups[0].Instances[0].InstanceId' --output text)"])
}

output "make_the_deployment" {
  description = "On that machine, a few minutes after it is made: makes the deployment, gives the root user's code, and hands you the roots' private keys, encrypted under a passphrase that you type"
  value       = "sudo decentai-deploy"
}

output "store" {
  description = "Where the machines start from, in the Parameter Store. What is under it stays when everything else is destroyed"
  value       = local.path
}
