# DecentAI on Google Cloud

A Terraform configuration. What it makes, its settings and the one step after it are in [the cloud's README](../README.md).

## Making it

With Terraform 1.3 or later, and the Google Cloud CLI signed in (`gcloud auth application-default login`), in this
directory:

```sh
terraform init
terraform apply -var project_id=my-project -var region=europe-west1 -var domain=ai.example.com -var email=you@example.com
```

It takes about 5 minutes. Terraform keeps what it made in its state, with the databases' passwords: keep it in a place of
your own, such as an encrypted bucket ([backends](https://developer.hashicorp.com/terraform/language/backend)).

## Its own settings

| Variable | Is | Unless said |
|---|---|---|
| `project_id` | the project | |
| `region` | where everything runs | |
| `dns_zone` | the name of a Cloud DNS managed zone of the project that holds the domain | none: you point it |
| `main_machine_type`, `worker_machine_type` | any Compute Engine type, ARM (`c4a-`, `t2a-`, `n4a-`) too | `e2-standard-2` |

## What it makes

- **The APIs** that it needs, turned on where they aren't.
- **A network** with one subnet, 10.80.0.0/20, in every zone of the region.
- **Two network load balancers**: one for people, with a fixed address, and an inner one to the controllers.
- **Two managed instance groups**, over the region's zones. Their machines are reached through IAP, and SSH is open to
  nothing else.
- **Three Firestore databases** with MongoDB compatibility: the controllers', the monitors' and the api nodes', each with a
  login that opens no other. There is no size to choose: Google scales them, and asks for what is used.
- **A Cloud Storage bucket**, closed to the public.
- **The store**: secrets in Secret Manager, whose names begin with `<name>-`.
- **Two service accounts**, one for each kind of machine.

## Good to know

- **The first start takes some minutes longer** than elsewhere: a new Firestore database makes its indexes then.
- **Firestore nests a document 20 deep at most**: what an agent sends deeper than that is refused.

## What it costs

The machines, the two load balancers and the addresses, at Google's own prices, and for the databases what is read, written
and kept.
