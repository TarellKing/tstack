# tstack

Generic, reusable agent skills in the Claude/Cursor `SKILL.md` format. Each skill is a self-contained procedure an agent can follow: YAML frontmatter for discovery, then plain-English instructions.

This repository is the public source of truth for those skills. Pull them one way into any environment that needs them. Do not push environment-specific copies, config, or data back here.

## Hard rules

- **Zero company or employer data.** No internal hostnames, account IDs, ARNs, bucket names, real config values, customer data, or org-specific resource names.
- **No secrets.** No tokens, keys, passwords, connection strings, or `.env` files.
- **Skills stay generic.** Write procedures that discover values from the current repo, CI, or the user. Never bake in a real environment.
- **One-way pull.** Copy or symlink skills *from* this repo *into* a work environment (`.claude/skills`, `.cursor/skills`, or a personal skills directory). Do not commit work-environment overlays, local patches with private details, or generated evidence back into tstack.

If a skill cannot be written without a private value, it does not belong in this repo.

## Layout

```text
tstack/
├── README.md
├── .github/workflows/ci.yml    # secret scan + skill lint on PRs and main
├── scripts/
│   └── lint-skills.py          # frontmatter and layout checks
├── tests/                      # lint and helper-script tests
└── skills/
    └── <skill-name>/
        ├── SKILL.md            # required: name + description frontmatter
        └── …                   # optional helper scripts, templates, references
```

Every skill lives in `skills/<skill-name>/`. The folder name must match the `name` field in `SKILL.md`.

## Install and use a skill

Copy or symlink a skill directory into the skills folder your agent already loads.

**Claude Code (project):**

```bash
mkdir -p .claude/skills
ln -s /path/to/tstack/skills/ship-and-verify .claude/skills/ship-and-verify
# or: cp -R /path/to/tstack/skills/ship-and-verify .claude/skills/
```

**Claude Code (personal):**

```bash
mkdir -p ~/.claude/skills
ln -s /path/to/tstack/skills/ship-and-verify ~/.claude/skills/ship-and-verify
```

**Cursor (project):**

```bash
mkdir -p .cursor/skills
ln -s /path/to/tstack/skills/ship-and-verify .cursor/skills/ship-and-verify
```

**Cursor (personal):**

```bash
mkdir -p ~/.cursor/skills
ln -s /path/to/tstack/skills/ship-and-verify ~/.cursor/skills/ship-and-verify
```

Invoke a skill by name (for example `/ship-and-verify`) or let the agent select it from the `description` when the task matches.

Symlinks keep a work environment on the public skill. If you copy instead, treat the copy as disposable and re-pull from tstack when the skill changes. Do not edit private values into the copy and then push those edits here.

## Add a new skill

1. Create `skills/<skill-name>/SKILL.md`. Use lowercase letters, numbers, and hyphens only. The folder name and frontmatter `name` must match.
2. Put YAML frontmatter at the top:

   ```yaml
   ---
   name: skill-name
   description: What the skill does. Use when <the situations that should trigger it>.
   ---
   ```

   `description` must say both what the skill does and when to use it (max 1024 characters).
3. Write the body as a procedure you would hand a teammate: steps, safety limits, and the expected output.
4. Optional helper scripts, checklists, or templates may sit beside `SKILL.md`. Keep them generic.
5. Run the local checks:

   ```bash
   python3 scripts/lint-skills.py
   bash tests/run.sh
   ```

6. Open a pull request. CI runs gitleaks and the skill lint on every PR and on pushes to `main`.

## First skill

[`skills/ship-and-verify`](skills/ship-and-verify/SKILL.md) encodes the usual follow-up after a code change: decide local vs cloud, prove the change, wait for CI without busy-polling, verify in the target environment, and finish with a PASS/FAIL evidence report.

## Local checks

```bash
python3 scripts/lint-skills.py
bash tests/run.sh
```

CI installs [gitleaks](https://github.com/gitleaks/gitleaks) and runs the same lint and tests. No paid services and no model tokens are required.
