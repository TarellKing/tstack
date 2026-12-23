# Development environment tools

This file lists the tools to install on a machine that uses these skills. Install the core tools on every machine. Install a tool from the other groups when a project needs it.

This repository is public. List only tool names and public install links. Do not add account IDs, profile names, hostnames, or credentials.

## Core

| Tool | Command | Why |
| --- | --- | --- |
| [Git](https://git-scm.com/downloads) | `git` | Version control, and cloning this repo |
| [GitHub CLI](https://cli.github.com) | `gh` | Pull requests, CI checks, `ship-and-verify`, the pstack PR watcher |
| [Node.js](https://nodejs.org) 24 LTS, through [nvm](https://github.com/nvm-sh/nvm) | `node`, `npm` | Agent CLIs, JavaScript projects, `statechart` |
| [Bun](https://bun.sh) | `bun` | The pstack PR watcher |
| [Python 3](https://www.python.org/downloads/) | `python3` | This repo's lint script, other scripts |
| [uv](https://docs.astral.sh/uv/) | `uv` | Python packages and virtual environments |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | `rg` | Code search, the pstack worktree audit |
| [jq](https://jqlang.org) | `jq` | JSON in scripts, the pstack worktree audit |
| curl, unzip, make, a C compiler | `curl`, `unzip`, `make`, `gcc` | Installers and builds (`build-essential` on Debian and Ubuntu) |
| [Docker Engine](https://docs.docker.com/engine/install/) with Compose v2 | `docker` | Local services |
| [Claude Code](https://code.claude.com/docs) or another agent CLI | `claude` | Loads and runs the skills |

Install ripgrep even if `rg` already works inside your agent. Some agents define `rg` as a shell function, and scripts cannot call it. Without the real binary, the pstack worktree audit cannot tell that a chat used a worktree recently, and it may list that worktree as safe to remove.

## Cloud and infrastructure

No skill calls these tools by name. `ship-and-verify` uses the ones your project deploys with.

| Tool | Command | Install when |
| --- | --- | --- |
| [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `aws` | The project uses AWS |
| [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) | `session-manager-plugin` | You open shells with `aws ssm start-session` |
| [Terraform](https://developer.hashicorp.com/terraform/install) | `terraform` | The project has `.tf` files |
| [Google Cloud CLI](https://cloud.google.com/sdk/docs/install) | `gcloud` | The project uses Google Cloud |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | `kubectl` | The project deploys to Kubernetes |

## Code quality and security

| Tool | Command | Why |
| --- | --- | --- |
| [gitleaks](https://github.com/gitleaks/gitleaks) | `gitleaks` | Finds secrets before you push. This repo's CI also runs it |
| [ShellCheck](https://www.shellcheck.net) | `shellcheck` | Finds bugs in shell scripts |

## Optional

| Tool | Command | Install when |
| --- | --- | --- |
| [mise](https://mise.jdx.dev) | `mise` | You use `/statechart`, which installs Java, TLC, and Lean through mise |
| [tmux](https://github.com/tmux/tmux/wiki) | `tmux` | You need a session to keep running after you disconnect |
| [Tailscale](https://tailscale.com/download) | `tailscale` | You connect your machines over a private network |

## Check a machine

This command prints each missing tool. It does not install or change anything.

```bash
bash -c 'for t in git gh node npm bun python3 uv rg jq curl unzip make gcc docker claude \
  aws session-manager-plugin terraform gcloud kubectl gitleaks shellcheck mise tmux tailscale; do
  command -v "$t" >/dev/null || echo "missing: $t"
done
docker compose version >/dev/null 2>&1 || echo "missing: docker compose v2"'
```

## Sign in

Sign in to each CLI on each machine:

- `gh auth login`
- `claude`, then `/login`
- `aws login` or `aws configure sso`, then `aws sts get-caller-identity` to confirm
- `gcloud auth login`

Never commit the credentials that these commands create.
