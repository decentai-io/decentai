# DecentAI on Google Cloud, on one machine

This directory is a Terraform configuration: a machine that runs a whole deployment, and workers that add runtimes
and sandboxes to it. What it makes, and the one step after it, are in [the small recipe's README](../README.md).
`machine.sh` and `worker.sh` are what each machine runs once, when it is made: the configuration puts them in.

## Making it

With Terraform 1.3 or later, and the Google Cloud CLI signed in (`gcloud auth application-default login`), in this
directory:

```sh
terraform init
terraform apply -var project_id=my-project -var domain=ai.example.com -var email=you@example.com
```

It takes about 2 minutes, and the machine about 2 more to be ready. Terraform keeps what it made in its state, in this
directory unless you give it another place: keep it, to change or destroy the deployment later.

## What it asks

| Variable | Is | Unless said |
|---|---|---|
| `project_id` | the project | |
| `domain` | where people reach DecentAI, such as `ai.example.com` | |
| `email` | the root user's email, which Let's Encrypt is given too | |
| `dns_zone` | a Cloud DNS managed zone of the project that holds the domain: the domain is pointed at the machine there | none: you point it |
| `zone` | where the machines run | `europe-west1-b` |
| `name` | the start of every name here, and of the secrets: no other secret of the project may start with it | `decentai` |
| `decentai_version` | DecentAI's version, installed when a machine is made | `1.0.0` |
| `machine_type` | the machine's type, 8 GB of memory at least: `e2-standard-`, `n2d-standard-` or `t2a-standard-` (ARM) and 2, 4 or 8 | `e2-standard-2` |
| `disk_size` | the machine's disk, in GB | `40` |
| `workers` | how many workers | `0` |
| `worker_machine_type` | each worker's type | `e2-standard-2` |
| `worker_kinds` | the nodes each worker runs | `["runtime", "sandbox"]` |
| `ssh_source_ranges` | where SSH may come from | Google's range for IAP |

## What it gives

| Output | Is |
|---|---|
| `address` | `https://` and the domain |
| `machine_ip` | the machine's public address, a static one |
| `point_the_domain` | the A record your DNS holds, where no zone was named |
| `connect` | `gcloud compute ssh` to the machine through IAP, which the console's SSH button uses too |
| `make_the_deployment` | the command to run on the machine |
| `store` | `gcp:<project>/<name>`, the Secret Manager secrets that the workers start from |

## What it makes

- It turns on the Compute Engine and Secret Manager APIs, where they aren't on, and Cloud DNS's where a zone is named.
- A VPC network with one subnet, 10.80.0.0/24.
- Three firewall rules: 443 and 80 from anywhere to the machine; 8004 to 8009 between the deployment's machines; SSH
  from `ssh_source_ranges`.
- The machine, with a balanced persistent disk and a static address, run as a service account that may write the
  secrets whose name starts with `<name>-`, and those alone.
- The workers, a managed instance group of the size you ask for, each with an address for what it fetches, run as a
  service account that may read those secrets.
- The secrets the machine writes, made beforehand, so that `terraform destroy` takes them away.

## Changing it later

`terraform apply` with other values may change the number of workers and their type, and the machine's type: the
machine is stopped for it, and started again. A newer Ubuntu image changes neither the machine nor the running
workers: only workers made later start from it.
