# DecentAI in your cloud

There are two ways:

| | For | Where everything is kept |
|---|---|---|
| **The cloud recipe**, this page | an organization: as many machines as you need, none of which matters by itself | the cloud's own managed databases and storage |
| [**The small recipe**](small/README.md) | one person or a small team: one machine | that machine's disk |

On one computer of your own, with no cloud at all, see [the guide for one computer](../local/README.md).

## The cloud recipe

The same design on each cloud, as a Terraform configuration with the same settings:

| Cloud | Recipe | Its databases | Its files |
|---|---|---|---|
| AWS | [aws/](aws/README.md) | Amazon DocumentDB | S3 |
| Azure | [azure/](azure/README.md) | Azure DocumentDB | Blob Storage |
| Google Cloud | [gcp/](gcp/README.md) | Firestore with MongoDB compatibility | Cloud Storage |

```
                       people
                          │  443, 80
                  ┌───────▼───────┐
                  │ load balancer │   passes each connection on: TLS ends at DecentAI's own edge
                  └───────┬───────┘
          ┌───────────────┼───────────────┐
   ┌──────▼──────┐ ┌──────▼──────┐ ┌──────▼──────┐      a scaling group: as many as you say
   │    main     │ │    main     │ │    main     │      each has a controller, a monitor,
   └──────┬──────┘ └──────┬──────┘ └──────┬──────┘      an api node and an edge
          └───────┬───────┴───────┬───────┘
                  │               │ inner load balancer, 8004
   ┌──────────────▼────────────┐  │
   │ managed databases, files, │  ├──────────────┐
   │ and the secret store      │  │              │
   └───────────────────────────┘ ┌▼───────┐ ┌────▼───┐   a second scaling group: as many as you say
                                 │ worker │ │ worker │   each has a runtime and a sandbox
                                 └────────┘ └────────┘
```

- **Main machines serve people**, and **workers do the work**: they run the sessions and the agents' programs. Grow
  each by itself.
- **Nothing that matters is on a machine.** What is kept is in the managed databases and the storage. A machine that is
  lost is replaced by another, which starts from the store and joins by itself.
- **The controllers have a database server of their own**: it holds the key that lets machines into the deployment. Only
  the main machines reach any database, and workers none.
- **The store** is the cloud's own secret store. Each machine reads it with its own cloud identity: a worker its own part
  alone. No credential is typed anywhere.
- **Databases are backed up each day by the cloud**, and kept for seven days or more.

## Making it

1. **Apply the recipe**, with your domain and your email. Each recipe's page has the commands.

2. **Point the domain** at the address of the output `point_the_domain`. Where you name a zone of the same cloud that
   holds the domain, the recipe does it.

3. **Open a shell on any one main machine**, with the output `connect`, a few minutes later, and run:

   ```sh
   sudo decentai-deploy
   ```

   It asks for a passphrase, makes the deployment, and prints the root user's code: open `https://<your domain>` and sign
   in with your email and that code, which sets your password. It then shows the private keys of the deployment's two
   roots, encrypted under your passphrase. Copy them to a password manager or an encrypted drive, and type `copied`: they
   are deleted from the machine.

The other machines join by themselves within a few minutes.

The recipe doesn't do step 3 by itself, on purpose: the keys would be written to a log that the cloud keeps. Run by you,
they go to you alone. Once a year the deployment's signing certificate is renewed with them. Without them, no machine can
join once that certificate ends.

## Its settings

These are the same on each cloud. What is a cloud's own is on its page.

| Variable | Is | Unless said |
|---|---|---|
| `domain` | where people reach DecentAI, such as `ai.example.com` | |
| `email` | the root user's email, which Let's Encrypt is given too | |
| `dns_zone` | a DNS zone of the same cloud that holds the domain | none: you point it |
| `name` | the start of every name that the recipe makes | `decentai` |
| `main_machines`, `worker_machines` | how many of each | 1 and 1 |
| `main_machine_type`, `worker_machine_type` | their types: 4 GB of memory at least, Intel, AMD or ARM | 2 CPU cores and 8 GB |
| `worker_kinds` | what each worker runs | `["runtime", "sandbox"]` |
| `decentai_version` | the version that a machine is made with | `1.0.0` |
| `api_variables` | more variables of the api nodes, such as the server that sends mail: `{ API_MAIL_SERVER = "smtp.example.com:587", API_MAIL_FROM = "DecentAI <no-reply@example.com>", API_MAIL_USERNAME = "…", API_MAIL_PASSWORD = "…" }` | none: no mail is sent |
| `protect` | keeps the databases and the files from being deleted | `true` |

**Without a licence** a deployment is free for 3 users, one api node, one runtime and one sandbox: one main machine and one
worker. A licence lets in more: until then, a further machine's nodes wait. The operator's page **Licence** shows what to
send us, at [support@decentai.io](mailto:support@decentai.io).

## Changing it

- **More or fewer machines**: apply the recipe with other numbers.
- **Another type of machine** holds for machines made later. Delete the running ones one at a time, and each is replaced.
- **A variable of a node**, such as a proxy: change the item `config-<kind>` in the store, and start the nodes of that kind
  again: `sudo docker restart decentai-<kind>`, on each machine.

## Upgrading

On each machine, one at a time:

```sh
curl -fsSL https://decentai.io/install.sh | sudo DECENTAI_VERSION=<version> sh
sudo decentai upgrade ghcr.io/decentai-io/decentai:<version>
```

Then apply the recipe with the new `decentai_version`, for the machines made later.

## Deleting

Apply the recipe with `-var protect=false` first, and then `terraform destroy`. It deletes the machines, the databases and
every file. Nothing is kept.
