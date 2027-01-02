# DecentAI on AWS, on one machine

[decentai.yaml](decentai.yaml) is a CloudFormation template: a machine that runs a whole deployment, and workers that
add runtimes and sandboxes to it. What it makes, and the one step after it, are in [the small recipe's README](../README.md).

## Making it

In the console: **CloudFormation › Create stack › With new resources**, then **Upload a template file**, and
`decentai.yaml`. It makes roles for its machines, so tick that you acknowledge it.

With the AWS CLI:

```sh
aws cloudformation create-stack --stack-name decentai --template-body file://decentai.yaml \
  --capabilities CAPABILITY_IAM \
  --parameters ParameterKey=Domain,ParameterValue=ai.example.com ParameterKey=Email,ParameterValue=you@example.com
aws cloudformation wait stack-create-complete --stack-name decentai
aws cloudformation describe-stacks --stack-name decentai --query "Stacks[0].Outputs"
```

It takes about 4 minutes, and the machine about 2 more to be ready.

## What it asks

| Parameter | Is | Unless said |
|---|---|---|
| `Domain` | where people reach DecentAI, such as `ai.example.com` | |
| `Email` | the root user's email, which Let's Encrypt is given too | |
| `HostedZoneId` | a Route 53 hosted zone that holds the domain: the domain is pointed at the machine there | none: you point it |
| `Version` | DecentAI's version, installed when a machine is made | `1.0.0` |
| `MachineType` | the machine's type, 8 GB of memory at least. `t4g`, `m7g` and `c7g` are ARM (Graviton). | `t3.large` |
| `DiskSize` | the machine's disk, in GB | `40` |
| `Workers` | how many workers | `0` |
| `WorkerType` | each worker's type | `t3.large` |
| `WorkerKinds` | the nodes each worker runs: `runtime sandbox`, `sandbox` or `runtime` | `runtime sandbox` |

## What it gives

| Output | Is |
|---|---|
| `Address` | `https://` and the domain |
| `MachineIp` | the machine's public address, an Elastic IP |
| `PointTheDomain` | the A record your DNS holds, where no hosted zone was named |
| `Connect` | Session Manager in the console: a shell on the machine, with no SSH and no open port |
| `ConnectWithTheCli` | the same with the AWS CLI, which needs its Session Manager plugin |
| `MakeTheDeployment` | the command to run on the machine |
| `Store` | `aws:/decentai/<stack>`, the Parameter Store path that the workers start from |

## What it makes

- A VPC, 10.80.0.0/16, with one public subnet, an internet gateway and its route.
- Two security groups: the web one, 443 and 80 from anywhere, which the machine alone is in; the nodes' one, 8004 to
  8009 from itself, which every machine is in.
- The machine, an instance with an encrypted gp3 disk and an Elastic IP. Its role may use Session Manager, and write
  and read the parameters under `/decentai/<stack>/`.
- The workers, an Auto Scaling group of the size you ask for. Their role may use Session Manager, and read those
  parameters.
- Every machine asks its metadata with IMDSv2 only, which the nodes' containers reach too.
- A small Lambda function, which finds Ubuntu's newest image once, when the stack is made, so that updating the stack
  later keeps the machine as it is; and, when the stack is deleted, deletes the parameters the machine wrote.

## Changing it later

An update of the stack may change the number of workers and their type, and the machine's type within its kind of
processor. Changing the machine to the other kind (Intel to Graviton, or back) makes it anew, without the deployment.
`Domain`, `Email` and `Version` are only used when a machine is made: changing them restarts the machine, and changes
nothing else.
