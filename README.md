# DecentAI

DecentAI is an agentic AI platform you run yourself: on a server, in your data centre or in your cloud. People ask
an assistant for work in plain words, in sessions; the assistant does it through agents, each of which declares in
advance what it may do, is checked at every call, and is recorded.

This repository holds no source. It is where DecentAI's releases are described.

## Installing it

**On your own computer**, to try it or to use it there: Linux, Windows or macOS, at `http://localhost:4280`, with no
domain. [The guide for one computer](local/README.md) has every step, also for an assistant that installs it for you.

**On a server**: a Linux machine (x86_64 or arm64, 8 GB of memory or more) with a domain that points at it:

```sh
curl -fsSL https://decentai.io/install.sh | sudo sh
sudo decentai install --domain ai.example.com --email you@example.com
```

That makes a whole deployment on the machine: its own two roots, its databases, one node of each of the six
kinds, a root user and an operator with your email, and the address at your domain. The roots' private keys are handed
to you, encrypted under a passphrase of yours, and deleted from the machine. More machines join with one line each,
which the operator's page shows, or from your cloud's secret store.

**In a cloud, for an organization**: [the cloud recipe](cloud/README.md), in Terraform, the same on AWS, Azure and Google
Cloud. As many machines as you need stand behind a load balancer, and everything is kept in the cloud's own managed
databases and storage.

**In a cloud, on one machine**: [the small recipe](cloud/small/README.md), for one person or a small team, with everything
kept on that machine's disk.

**[The install guide](https://decentai.io/install)**: one machine, more machines, AWS, Azure and Google Cloud, a
machine behind a router, and every setting of each kind of node.

## What a release is

| | |
|---|---|
| `ghcr.io/decentai-io/decentai:X.Y.Z` | the one image, for Intel and AMD (`linux/amd64`) and ARM (`linux/arm64`). It holds every kind of node (controller, monitor, api node, runtime, sandbox, edge), the `decentai` command, and the web app's files. Its code is compiled: it holds no source. It is signed with [cosign](https://docs.sigstore.dev/), keyless, by the workflow that built it. |
| `https://decentai.io/install.sh` | prepares a Linux machine, fetches the image of the version it names, and puts the `decentai` command there |
| `ghcr.io/decentai-io/relay` | a relay, for a node that nothing can connect to: open source, [decentai-relay](https://github.com/decentai-io/decentai-relay) |

## The apps

- **In a browser**: the web app, served by the deployment's edge at each address.
- **On a phone**: the DecentAI app, on the [App Store](https://apps.apple.com/app/id6825692622) and
  [Google Play](https://play.google.com/store/apps/details?id=io.decentai.app), given your deployment's address.
- **On a Windows or Mac computer**: the DecentAI desktop app, from this repository's
  [releases](https://github.com/decentai-io/decentai/releases/latest). It runs a whole DecentAI on the computer, in a
  small Linux of its own, and updates itself.

## Licence

DecentAI is proprietary software of DECENT INTELLIGENCE ARTIFICIAL SERVICES. Without a licence a deployment runs
free: 3 users, one api node, one runtime and one sandbox, with no end. A licence is a file signed for your deployment's
roots: it sets how many users there may be, how many api nodes, runtimes and sandboxes may run at once, and until when.
Nothing is ever deleted because of a licence. The operator's page Licence shows what to send us.

The agents are open source, under Apache 2.0:
[decentai-official-agents](https://github.com/decentai-io/decentai-official-agents) and
[decentai-browser-agent](https://github.com/decentai-io/decentai-browser-agent).

For a licence, or any question: [support@decentai.io](mailto:support@decentai.io), [decentai.io](https://decentai.io).
