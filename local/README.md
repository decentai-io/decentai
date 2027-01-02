# DecentAI on your own computer

A whole DecentAI on one computer, reached at `http://localhost:4280` from that computer alone. It needs no domain and
opens no port to the network.

| | |
|---|---|
| **The computer** | Linux, Windows 10 or 11, or macOS, on an Intel, AMD or ARM processor, with 8 GB of memory or more and 10 GB of free disk |
| **Docker** | version 28 or later. On Windows and macOS, [Docker Desktop](https://www.docker.com/products/docker-desktop/), started, with Linux containers, and with 4 GB of memory or more. On Linux, the first command installs it where there is none. |
| **The internet** | to fetch the image, and for the assistant to reach its model |
| **A key of a model provider** | such as Anthropic, OpenAI or Google. It is typed in the app later, and the installation doesn't ask for it. |

## Installing it

Put your own email in place of `you@example.com`. Nothing is sent to it: it is what you sign in with.

### Linux

```sh
mkdir -p ~/decentai && cd ~/decentai
curl -fsSL https://decentai.io/install.sh | sudo sh
sudo decentai install --local-port 4280 --email you@example.com
```

### Windows

In PowerShell, with Docker Desktop running. The first block gives this window the command `decentai`:

```powershell
mkdir ~/decentai -Force | Out-Null; cd ~/decentai
function decentai { docker run --rm -it --user 0 --network host -v /var/run/docker.sock:/var/run/docker.sock -v decentai-host:/etc/decentai -v "${PWD}:/here" -w /here -e DECENTAI_HERE=/here -e DECENTAI_IMAGE=ghcr.io/decentai-io/decentai:1.0.0 -e DECENTAI_ROOTS_PASSPHRASE --entrypoint decentai ghcr.io/decentai-io/decentai:1.0.0 @args }
```

```powershell
decentai install --local-port 4280 --email you@example.com
```

### macOS

In Terminal, with Docker Desktop running. The first block gives this window the command `decentai`:

```sh
mkdir -p ~/decentai && cd ~/decentai
decentai() { docker run --rm -it --user 0 --network host -v /var/run/docker.sock:/var/run/docker.sock -v decentai-host:/etc/decentai -v "$PWD:/here" -w /here -e DECENTAI_HERE=/here -e DECENTAI_IMAGE=ghcr.io/decentai-io/decentai:1.0.0 -e DECENTAI_ROOTS_PASSPHRASE --entrypoint decentai ghcr.io/decentai-io/decentai:1.0.0 "$@"; }
```

```sh
decentai install --local-port 4280 --email you@example.com
```

## What it asks and shows

It takes about five minutes, and longer where the internet or the disk is slow.

1. **It asks for a passphrase**, 12 characters at least, twice. It protects the two files of step 3.
2. **It prints two codes**, the root user's and the operator's. Each works once, to choose a password with. Copy both.
   - The **root user** works in the app, and manages its organizations and users.
   - The **operator** looks after the nodes. It is you too, with the same email, and with a password of its own.
3. **It puts two files in the directory you are in**, `root-primary-….txt` and `root-backup-….txt`: the keys that this
   DecentAI trusts, encrypted under your passphrase. Copy them to another directory, then type `copied`. They are needed
   once a year, to renew a certificate.

## Signing in

1. Open [http://localhost:4280/set-password](http://localhost:4280/set-password), with your email and the root user's
   code, and choose a password.
2. Sign in. You are in an organization, **Main**, with a space of your own, **Personal**, and one to share, **General**.
3. **Connections**, then **New model connection**: choose your provider, and give its key.
4. **Agent sources**, then **Add Official agents**, and install the agents you want. Without one, the assistant only
   talks.
5. **Sessions**: write what you want done.

The **Guide**, in the bar of the app, explains the rest. The operator's password is set at
[http://localhost:4280/operator](http://localhost:4280/operator), with **Have a code?**.

## Installing it with nobody at the keyboard

For a script, or for an assistant such as Claude Code that installs it for you. Three things differ:

- **The passphrase is given in `DECENTAI_ROOTS_PASSPHRASE`**, 12 characters at least.
- **On Windows and macOS, `docker run` takes `-i` in place of `-it`** in the command above: there is no terminal.
- **The two files are shown in what it writes, and not left in the directory.** So keep what it writes in a file. It has
  the two codes too.

Linux, where `sudo` asks for no password, or as root without it:

```sh
sudo DECENTAI_ROOTS_PASSPHRASE='<a passphrase>' decentai install --local-port 4280 --email you@example.com < /dev/null > install.txt 2>&1
```

Windows, after the first block with `-i`:

```powershell
$env:DECENTAI_ROOTS_PASSPHRASE = '<a passphrase>'
decentai install --local-port 4280 --email you@example.com > install.txt
```

macOS, after the first block with `-i`:

```sh
DECENTAI_ROOTS_PASSPHRASE='<a passphrase>' decentai install --local-port 4280 --email you@example.com < /dev/null > install.txt 2>&1
```

It is done when `http://localhost:4280` answers and `docker ps` shows nine containers named `decentai-…`. The person
then takes the codes from `install.txt`, and keeps the file and the passphrase in two places. They choose the passwords
and type the provider's key themselves, in the app.

## Looking after it

| To | Run |
|---|---|
| see its parts | `docker ps` |
| read what one wrote | `docker logs decentai-api` |
| stop it | `docker stop -t 110 $(docker ps -q --filter name=decentai-)` |
| start it again | `docker start $(docker ps -aq --filter name=decentai-)` |
| have a new code for the root user | `decentai root-user add you@example.com --name "Your Name"` |
| remove it, **with everything in it, for good** | `decentai remove all --forget` |

On Linux, write `sudo` before each. On Windows and macOS, `decentai` is there in the window where you gave the first
block: give it again in a new one. Docker starts DecentAI by itself when the computer starts, unless you stopped it.

## Taking the newest version

What is in it stays. Each part stops, letting its work end, and starts again from the new image. It takes a few minutes.

Linux:

```sh
curl -fsSL https://decentai.io/install.sh | sudo sh
sudo decentai upgrade ghcr.io/decentai-io/decentai:1.0.0
```

Windows and macOS, in a window where you gave the first block:

```sh
docker pull ghcr.io/decentai-io/decentai:1.0.0
decentai upgrade ghcr.io/decentai-io/decentai:1.0.0
```

## When something is wrong

| You see | Do |
|---|---|
| `failed to connect to the docker API` | Start Docker Desktop, wait until it says that it is running, and run the command again |
| `invalid --security-opt … writable-cgroups` | Docker is older than version 28: update it, run `decentai remove all --forget`, then install again |
| `the input device is not a TTY` | There is no terminal: use `-i` in place of `-it`, and give the passphrase as above |
| the port is in use | Choose another from 1024 to 65535, such as `--local-port 4380`, and open that one |
| it stopped halfway, and says why | Run `decentai remove all --forget`, which takes away what it made, then install again |
| anything else | Write to [support@decentai.io](mailto:support@decentai.io) with what it said, and never with a code, a key or the two files |
