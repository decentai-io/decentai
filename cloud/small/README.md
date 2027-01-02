# The small recipe: one machine in your cloud

For one person or a small team. One machine runs the whole deployment, and everything is kept on its disk: back that disk up,
with the cloud's own snapshots. Workers may be added to it. For many people, or where no single machine may matter, use [the
cloud recipe](../README.md) instead: it can't be made from this one later.

A recipe for each cloud makes the machine. Then one command on it makes the deployment.

| Cloud | Recipe | Run with |
|---|---|---|
| AWS | [aws/decentai.yaml](aws/README.md) | CloudFormation |
| Azure | [azure/main.bicep](azure/README.md) | Bicep, with the Azure CLI |
| Google Cloud | [gcp/](gcp/README.md) | Terraform |

## What a recipe makes

| | |
|---|---|
| **A network of its own** | one subnet, 10.80.0.0/24 |
| **The machine** | Ubuntu 24.04 LTS, with a fixed public address and the `decentai` command of the version you choose. It runs every kind of node, once the deployment is made. |
| **Workers**, none unless you ask | machines that each run a runtime and a sandbox, or one of them, started from the store |
| **The store** | the cloud's own secret store: AWS Parameter Store, an Azure Key Vault of its own, or Google Secret Manager. The machine's cloud identity writes it, and the workers' read it. No credential is given to anything. |
| **The firewall** | 443 and 80 from anywhere to the machine; 8004 to 8009 between the deployment's machines alone; SSH only from where you say (on AWS, none: Session Manager) |

## The one step that is yours

The domain points at the machine first: an A record to the address the recipe's outputs give. On AWS and Google
Cloud the recipe makes the record where you name a zone that holds the domain. On Azure, with no domain, the
machine's own name is used: `<label>.<region>.cloudapp.azure.com`.

A few minutes after the recipe is done, open a shell on the machine (the output `connect`), and run the command of the
output `makeTheDeployment`:

```sh
cd ~ && sudo decentai install --domain ai.example.com --email you@example.com
```

1. It asks for a passphrase, 12 characters at least.
2. It makes the deployment: its two roots, its databases, and a node of each kind.
3. It prints the root user's code. Open `https://<your domain>` and sign in with your email and that code, which
   sets your password.
4. It shows the private keys of the deployment's two roots, encrypted under your passphrase. Copy them off the
   machine, to a password manager or an encrypted drive, and type `copied`: they are deleted from the machine.

The recipe doesn't run this itself, on purpose: run by a recipe, the keys would be written where its output goes, a
log the cloud keeps. Run by you, they go to you alone. Once a year the deployment's signing certificate is renewed with
them; lost, the deployment can admit no node once that certificate ends.

## Workers

- **Within 5 minutes of the deployment being made, the machine fills the store**: where the controller is, the
  roots' certificates, and for each kind the workers run a join key and what its node here is started with. Again every 7 days, with join keys that last 30, so that
  a worker made later still joins. Until then, the workers wait.
- **Workers need a licence.** Without one a deployment is free for 3 users, one api node, one runtime and one sandbox,
  which the machine runs already: a worker's nodes wait until a licence lets them in. The operator's page **Licence**
  shows what to send us, at [support@decentai.io](mailto:support@decentai.io).
- **To change their number, run the recipe again** with another number: a stack update, a new deployment of the
  Bicep file, or `terraform apply`.

## Upgrading

Each machine is upgraded on itself:

```sh
curl -fsSL https://decentai.io/install.sh | sudo DECENTAI_VERSION=<version> sh
sudo decentai upgrade ghcr.io/decentai-io/decentai:<version>
```

The recipe's version is what is installed when a machine is made, and nothing more.

## Deleting

Deleting what the recipe made (the stack, the resource group, `terraform destroy`) deletes the machines, their disks,
which hold all the deployment's data, the network and the store. Nothing is kept.

## What it costs

The cloud's own prices for what the recipe makes: the machines, their disks, their public addresses, and the store.
DecentAI itself is free within the free licence.
