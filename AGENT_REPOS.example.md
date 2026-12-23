# Agent repo permissions

This file tells AI agents what they may do with Git and GitHub in each repository.

This copy is the skeleton. Agents read `AGENT_REPOS.local.md`, which Git ignores because it names real repositories. To set up a machine, copy the skeleton:

```bash
cp -n AGENT_REPOS.example.md AGENT_REPOS.local.md
```

Fill in the table. Then add the file's absolute path to your global agent instructions, and tell agents to read it before they merge.

Only the owner grants permissions. Agents must not add a row, or give a row more permissions, unless the owner asks.

## Default for every repository

When the requested work is done and its checks pass, do these steps without asking:

- Commit to a feature branch. Never commit directly to the default branch.
- Push the branch to GitHub.
- Open or update a pull request.

Do not merge unless the table below lists the repository with `Merge PRs: yes`. Otherwise, leave the pull request for the owner.

If the owner tells you not to commit, push, or open a pull request, follow the owner. If a repository has stricter rules, follow those rules.

## Repositories

Match the exact `owner/repo` from the Git remote. The default applies to every repository that is not in the table.

| Repository | Merge PRs | Method | Notes |
| --- | --- | --- | --- |
| `owner/example-repo` | no | - | Replace this row |

## Before merging

`Merge PRs: yes` covers pull requests the agent opened for work the owner asked for. All of these must be true:

- Every CI check passed on the latest commit. Missing, pending, or skipped required checks do not count as passed.
- There are no merge conflicts, requested changes, or unresolved review comments.
- The diff holds only the intended change, with no secrets.

Merge with the method in the table, then give the owner the pull request link. If a condition fails, fix the cause, or stop and tell the owner.

## Always ask first

The table never allows these actions. Ask the owner before each one:

- Merging a pull request someone else opened
- Force-pushing, or bypassing checks or branch protection
- Deleting a repository, or changing its settings or visibility
- Merging something that deploys to production, spends money, or destroys data
