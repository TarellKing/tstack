# Agent repo permissions

Tells AI agents what they may do with Git and GitHub in each repository.

This is the skeleton. The real file is `AGENT_REPOS.local.md`, which Git ignores because it names real repositories. To set up a machine:

```bash
cp -n AGENT_REPOS.example.md AGENT_REPOS.local.md
```

Then fill in the table and point your global agent instructions at the file's absolute path. Only the owner grants permissions. Agents must not add or widen a row unless the owner asks.

## Default for every repository

Do these without asking when the requested work is done and its checks pass:

- Commit to a feature branch, never directly to the default branch.
- Push the branch to GitHub.
- Open or update a pull request.

Do not merge. Leave the pull request for the owner, unless the repository is listed below with `Merge PRs: yes`.

If the owner says not to commit, push, or open a pull request, that wins. A repository's own stricter rules win too.

## Repositories

Match on the exact `owner/repo` from the Git remote. A repository that is not listed gets the default.

| Repository | Merge PRs | Method | Notes |
| --- | --- | --- | --- |
| `owner/example-repo` | no | - | Replace this row |

## Before merging

`Merge PRs: yes` covers pull requests the agent opened for work the owner asked for. All of these must be true:

- Every CI check passed on the latest commit. Missing, pending, or skipped required checks do not count as passed.
- There are no merge conflicts, requested changes, or unresolved review comments.
- The diff holds only the intended change, with no secrets.

Merge with the listed method, then report the pull request link. If any condition fails, fix it or stop and tell the owner.

## Always ask first

No row in the table grants these:

- Merging a pull request someone else opened
- Force-pushing, or bypassing checks or branch protection
- Deleting a repository, or changing its settings or visibility
- Merging something that deploys to production, spends money, or destroys data
