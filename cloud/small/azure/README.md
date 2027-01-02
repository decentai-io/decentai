# DecentAI on Azure, on one machine

[main.bicep](main.bicep) makes a machine that runs a whole deployment, and workers that add runtimes and sandboxes to
it. What it makes, and the one step after it, are in [the small recipe's README](../README.md). `machine.sh` and `worker.sh`
are what each machine runs once, when it is made: the Bicep file puts them in.

## Making it

With the Azure CLI, in this directory:

```sh
az group create --name decentai --location swedencentral
az deployment group create --resource-group decentai --template-file main.bicep \
  --parameters email=you@example.com sshPublicKey="$(cat ~/.ssh/id_ed25519.pub)" sshSource=203.0.113.7/32
az deployment group show --resource-group decentai --name main --query properties.outputs
```

It takes about 3 minutes, and the machine about 2 more to be ready. A resource group holds one deployment.

## What it asks

| Parameter | Is | Unless said |
|---|---|---|
| `email` | the root user's email, which Let's Encrypt is given too | |
| `sshPublicKey` | your SSH public key, for the machines' user | |
| `sshSource` | where SSH may come from: an address range, or `*` for anywhere | |
| `domain` | where people reach DecentAI, such as `ai.example.com`, which you point at the machine | the machine's own name |
| `label` | the machine's own name is `<label>.<region>.cloudapp.azure.com` | `decentai-` and 13 letters of the group |
| `adminUsername` | the machines' user | `azureuser` |
| `location` | the region | the resource group's |
| `name` | the start of every name here, and of the vault's secrets | `decentai` |
| `decentaiVersion` | DecentAI's version, installed when a machine is made | `1.0.0` |
| `machineSize` | the machine's size, 8 GB of memory at least. The `p` sizes are ARM. | `Standard_D2as_v5` |
| `diskSize` | the machine's disk, in GB | `40` |
| `workers` | how many workers | `0` |
| `workerSize` | each worker's size | `Standard_D2as_v5` |
| `workerKinds` | the nodes each worker runs: `runtime sandbox`, `sandbox` or `runtime` | `runtime sandbox` |

## What it gives

| Output | Is |
|---|---|
| `address` | `https://` and the domain |
| `machineIp` | the machine's public address |
| `pointTheDomain` | the A record your DNS holds, where you named a domain |
| `connect` | `ssh <user>@<the machine's own name>` |
| `makeTheDeployment` | the command to run on the machine |
| `store` | `azure:<vault>/<name>`, the Key Vault that the workers start from |

## What it makes

- A virtual network, 10.80.0.0/16, with one subnet, from which alone the vault is reached.
- Two network security groups: the machine's, 443 and 80 from the internet and SSH from `sshSource`; the workers',
  SSH from `sshSource`. The machines reach each other's nodes by Azure's own rule, inside the network.
- The machine, with a Premium SSD and a static public address of its own name, and a managed identity that is
  *Key Vault Secrets Officer* on the vault.
- The workers, a scale set of the size you ask for, each with a public address for what it fetches, and an identity
  that is *Key Vault Secrets User* on the vault.
- The vault, with Azure's roles for access, and deleted secrets kept 7 days.

## Changing it later

A new deployment of the file, with other values, may change the number of workers. The machine's own settings, what
it runs when it is made among them, aren't changed by Azure once it is made: upgrade it on itself.

## Deleting it

`az group delete --name decentai`. Azure keeps a deleted vault for 7 days, and its name with it: a new deployment in a
resource group of the same name within those days waits for it, or purges it first:
`az keyvault purge --name <vault>`.
