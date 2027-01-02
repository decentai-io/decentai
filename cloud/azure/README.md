# DecentAI on Azure

A Terraform configuration. What it makes, its settings and the one step after it are in [the cloud's README](../README.md).

## Making it

With Terraform 1.3 or later, and the Azure CLI signed in (`az login`), in this directory:

```sh
terraform init
terraform apply -var subscription_id=<your subscription> -var location=northeurope \
  -var domain=ai.example.com -var email=you@example.com \
  -var ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)" -var ssh_source=203.0.113.0/24
```

It takes about 15 minutes, most of it for the databases. Terraform keeps what it made in its state, with the databases'
passwords: keep it in a place of your own, such as an encrypted container
([backends](https://developer.hashicorp.com/terraform/language/backend)).

## Its own settings

| Variable | Is | Unless said |
|---|---|---|
| `subscription_id` | the subscription | |
| `location` | where everything runs. It has Azure DocumentDB. | |
| `ssh_public_key` | your SSH public key, which opens a shell on the machines | |
| `ssh_source` | where SSH may come from, such as `203.0.113.0/24` | |
| `dns_zone` | an Azure DNS zone that holds the domain: `{ name = "example.com", resource_group = "dns" }` | none: you point it |
| `main_machine_type`, `worker_machine_type` | any size, ARM (`Standard_D2ps_v6`) too | `Standard_D2as_v5` |
| `zones` | the zones that the machines are spread over, or `[]` where the location has none | `["1", "2", "3"]` |
| `database_tier` | how large each database is, such as `M10` or `M30` | `M10` |
| `database_disk` | each database's disk, in GB | `32` |
| `database_standby` | a second copy of each database in another zone. It needs `M30` or larger. | `false` |
| `files_replication` | how Azure keeps the files: `LRS`, `ZRS`, `GRS` or `GZRS` | `LRS` |

## What it makes

- **A resource group** of the deployment's name, which holds everything else.
- **A network**, 10.80.0.0/16, with a subnet for the machines and one for the databases.
- **Two load balancers**: one for people, with a fixed address, and an inner one to the controllers.
- **Two scale sets**, over the location's zones.
- **Two Azure DocumentDB clusters**, reached inside the network alone: the controllers', and one for the monitors and the api
  nodes.
- **A storage account** with a container, which the machines' subnet alone reaches.
- **The stores**: two Key Vaults, the main machines' and the workers', which the machines' subnet alone reaches.
- **Two managed identities**, one for each kind of machine.
- **Locks** on the databases and the storage while `protect` is true, which takes the role *Owner* or *User Access
  Administrator*.

## Good to know

Azure has no room for a new DocumentDB cluster in some locations at times: the recipe then ends with Azure's own words for
it. Delete what it made, and choose another location.

## What it costs

At the least, about 40 USD a month for the two databases, 35 for the load balancers, 15 for the private endpoints and 70 for
each machine of the default size. Azure's own prices hold.
