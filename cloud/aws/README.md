# DecentAI on AWS

A Terraform configuration. What it makes, its settings and the one step after it are in [the cloud's README](../README.md).

## Making it

With Terraform 1.3 or later, and the AWS CLI signed in, in this directory:

```sh
terraform init
terraform apply -var region=eu-west-1 -var domain=ai.example.com -var email=you@example.com
```

It takes about 15 minutes, most of it for the databases. Terraform keeps what it made in its state, with the databases'
passwords: keep it in a place of your own, such as an encrypted bucket
([backends](https://developer.hashicorp.com/terraform/language/backend)).

## Its own settings

| Variable | Is | Unless said |
|---|---|---|
| `region` | where everything runs | |
| `dns_zone` | the id of a Route 53 hosted zone that holds the domain | none: you point it |
| `main_machine_type`, `worker_machine_type` | any EC2 type, ARM (Graviton) too | `m7i.large` |
| `database_instances` | how many machines Amazon runs for each database: with 2, one takes over when the other is lost | `1` |
| `database_capacity` | the least and the most that each may be, in capacity units of about 2 GB of memory: Amazon scales it between them | `{ least = 0.5, most = 16 }` |

## What it makes

- **A network**, 10.80.0.0/16, with a subnet in each of two zones.
- **Two network load balancers**: one for people, with two fixed addresses, and an inner one to the controllers.
- **Two Auto Scaling groups**, over both zones. Their machines are reached by Session Manager, and no port is open for SSH.
- **Two Amazon DocumentDB clusters**, serverless and encrypted: the controllers', and one for the monitors and the api nodes.
- **An S3 bucket**, closed to the public.
- **The store**: parameters in the Parameter Store, under `/decentai/<name>-<six letters or digits>`.
- **Two roles**, one for each kind of machine, which allow the store, the bucket and Session Manager.

## What it costs

At the least, in Ireland, about 65 USD a month for the two databases, 35 for the load balancers, 15 for the public addresses
and 75 for each machine of the default type. Amazon's own prices hold.

## After deleting it

The parameters that the deployment wrote itself stay. This deletes them, with the output `store` as their path:

```sh
aws ssm get-parameters-by-path --recursive --path <store> --query "Parameters[].Name" --output text |
  xargs -n 10 aws ssm delete-parameters --names
```
