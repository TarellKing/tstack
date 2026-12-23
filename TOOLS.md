# Development environment tools

What to install on any machine that uses these skills. Install **Core** everywhere, and add the other groups when the work needs them.

Keep this list generic: tool names and public install links only. Account IDs, profile names, hostnames, and credentials do not belong here.

## Core

| Tool | Command | Why |
| --- | --- | --- |
| [Git](https://git-scm.com/downloads) | `git` | Everything |
| [GitHub CLI](https://cli.github.com) | `gh` | Pull requests, CI checks, `ship-and-verify`, the pstack PR watcher |
| [Node.js](https://nodejs.org) 24 LTS, through [nvm](https://github.com/nvm-sh/nvm) | `node`, `npm` | Agent CLIs, JavaScript projects, `statechart` |
| [Bun](https://bun.sh) | `bun` | The pstack PR watcher |
| [Python 3](https://www.python.org/downloads/) | `python3` | This repo's lint, scripting |
| [uv](https://docs.astral.sh/uv/) | `uv` | Python packages and virtual environments |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | `rg` | Code search, the pstack worktree audit |
| [jq](https://jqlang.org) | `jq` | JSON in scripts, the pstack worktree audit |
| curl, unzip, make, a C compiler | `curl`, `unzip`, `make`, `gcc` | Installers and builds (`build-essential` on Debian and Ubuntu) |
| [Docker Engine](https://docs.docker.com/engine/install/) with Compose v2 | `docker` | Local services |
| [Claude Code](https://code.claude.com/docs) or another agent CLI | `claude` | Runs the skills |

ripgrep must be a real binary on `PATH`. Some agent shells define `rg` as a shell function, which scripts cannot see.

## Cloud and infrastructure

No skill here calls these directly. `ship-and-verify` uses whichever ones the project deploys with.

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
| [gitleaks](https://github.com/gitleaks/gitleaks) | `gitleaks` | Catch secrets before a push. This repo's CI runs it too |
| [ShellCheck](https://www.shellcheck.net) | `shellcheck` | Lint shell scripts |

## Optional

| Tool | Command | Install when |
| --- | --- | --- |
| [mise](https://mise.jdx.dev) | `mise` | You use `/statechart`. It fetches the pinned Java, TLC, and Lean versions |
| [tmux](https://github.com/tmux/tmux/wiki) | `tmux` | You keep long sessions running on a remote machine |
| [Tailscale](https://tailscale.com/download) | `tailscale` | You need private access between your machines |

## Check a machine

Run this in bash. It prints each missing tool and changes nothing.

```bash
bash -c 'for t in git gh node npm bun python3 uv rg jq curl unzip make gcc docker claude \
  aws session-manager-plugin terraform gcloud kubectl gitleaks shellcheck mise tmux tailscale; do
  command -v "$t" >/dev/null || echo "missing: $t"
done
docker compose version >/dev/null 2>&1 || echo "missing: docker compose v2"'
```

## Sign in

Installing a CLI does not sign it in. Each machine needs its own login:

- `gh auth login`
- `claude`, then `/login`
- `aws login` or `aws configure sso`, then check with `aws sts get-caller-identity`
- `gcloud auth login`

Never commit the credentials these commands create.
