# Install tstack

You are installing **tstack**, a public collection of generic agent skills. Follow this file when a user asks you to install tstack, set up tstack skills, or points you at `AGENTS.md`.

Install **every** skill. Do not install only `ship-and-verify`. Do not invent extra skills, config values, hostnames, or credentials.

## Rules

- **One-way pull.** Copy or symlink skills *from* this repo *into* the user's tool directories. Never commit installed copies, local overlays, or private config back into tstack.
- **Zero company data.** Do not write employer names, internal hostnames, account IDs, tokens, or real environment values into the install, the repo, or your report.
- **No secrets.** Do not read, print, or store API keys, tokens, or `.env` files as part of install.
- **Do not clobber.** If a destination already exists and is not a tstack install of that same skill or agent, leave it alone and report a conflict.

## 1. Clone or locate the repo

Find a tstack checkout:

1. If the current workspace is already `TarellKing/tstack` (look for `skills/`, `pstack/skills/`, and this `AGENTS.md`), use that checkout.
2. Otherwise look for an existing clone the user named.
3. Otherwise clone it:

   ```bash
   git clone https://github.com/TarellKing/tstack.git
   ```

Record the absolute path of the checkout as `TSTACK_ROOT`. Confirm these exist:

- `$TSTACK_ROOT/skills/`
- `$TSTACK_ROOT/pstack/skills/`
- `$TSTACK_ROOT/pstack/agents/poteto-agent.md`
- `$TSTACK_ROOT/pstack/agents/comment-sicko.md`

If any are missing, stop and report what you found.

## 2. Detect the target tool and scope

Install into the skills directory the target tool already loads.

| Tool | Personal scope | Project scope |
| --- | --- | --- |
| Claude Code | `~/.claude/skills` | `.claude/skills` in the current project |
| Cursor | `~/.cursor/skills` | `.cursor/skills` in the current project |

Custom agents, when the tool supports them:

| Tool | Personal scope | Project scope |
| --- | --- | --- |
| Claude Code | `~/.claude/agents` | `.claude/agents` |
| Cursor | `~/.cursor/agents` | `.cursor/agents` |

Decide tool and scope in this order:

1. Use what the user explicitly named (`Claude Code`, `Cursor`, personal, project, or a destination path).
2. If you are already running inside Claude Code or Cursor, use that tool.
3. If the tool or scope is still ambiguous, **ask the user**. Do not guess a project vs personal install, and do not install into every tool you can find.

For another agent product (Codex or similar), ask the user for the skills directory and whether custom agents are supported. Do not invent a path.

Create the destination directories if they do not exist.

## 3. Install every skill

Collect the source directories:

- every directory in `$TSTACK_ROOT/skills/*`
- every directory in `$TSTACK_ROOT/pstack/skills/*`

Each of those directories is one skill. The install name is the directory name.

**Symlink by default.** Copy only when the environment cannot create symlinks (for example some Windows setups, or `ln -s` fails).

For each skill source `SRC` and destination `DEST=<skills-dir>/<skill-name>`:

1. If `DEST` does not exist, create a symlink to `SRC` (or copy `SRC` to `DEST` in copy mode).
2. If `DEST` is already a symlink to `SRC`, or a symlink to another path inside `TSTACK_ROOT`, refresh it: replace the link so it points at `SRC`.
3. If `DEST` is a copy from a previous tstack install **and** the user asked for copy mode, refresh the copy from `SRC`.
4. If `DEST` exists and is anything else (a real directory, a file, or a symlink outside tstack), **do not overwrite it**. Record a conflict and continue with the other skills.

Never delete or replace a non-tstack directory of the same name.

Idempotent re-runs are required: running this procedure twice should refresh tstack links and leave unrelated skills untouched.

## 4. Install agent definitions when supported

If the target tool supports custom agents, install:

- `$TSTACK_ROOT/pstack/agents/poteto-agent.md`
- `$TSTACK_ROOT/pstack/agents/comment-sicko.md`

Use the same symlink-by-default, refresh-or-conflict rules as skills. Destination names are `poteto-agent.md` and `comment-sicko.md` in the tool's agents directory.

If the tool does not support custom agents, skip this step and say so. The skills still install.

## 5. Verify

List what landed:

- installed skill names
- installed skill count
- installed agent names, if any
- conflicts, if any
- whether you used symlinks or copies
- tool, scope, and destination paths

The expected skill count is the number of directories in `skills/*` plus `pstack/skills/*`. If the installed tstack skill count is lower and there were no conflicts, the install is incomplete: fix it or report FAIL.

Do not claim success if required sources were missing or conflicts blocked a skill the user expected.

## 6. Update later

To update an existing install:

```bash
cd "$TSTACK_ROOT"
git pull
```

Then re-run this install procedure. Refresh tstack symlinks or copies, add any new skills, and report conflicts the same way. Do not edit files under `pstack/` by hand; that tree is an upstream snapshot.

## Report

End with a short result:

```text
PASS | FAIL
Repo: <TSTACK_ROOT>
Tool: <Claude Code | Cursor | other>
Scope: <personal | project>
Skills dir: <path>
Agents dir: <path or skipped>
Mode: symlink | copy
Installed skills (<count>): <names>
Installed agents: <names or none>
Conflicts: <none, or DEST paths left untouched>
```
