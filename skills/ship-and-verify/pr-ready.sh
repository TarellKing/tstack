#!/usr/bin/env bash
# Report whether a pull request is ready for a human to merge.
# Ready means that every check passed on the latest commit, every review
# comment has a reply, and no reviewer still requests changes.
# Uses only the GitHub REST API, so it works where GraphQL is blocked.
set -euo pipefail

PR=""
REPO=""
WAIT_SEC=0
INTERVAL_SEC=15

usage() {
  cat <<'EOF'
Usage: pr-ready.sh --pr NUMBER --repo OWNER/REPO [--wait SEC] [--interval SEC]

  --wait SEC      Keep checking for this long while checks are pending or
                  have not appeared (default: 0)
  --interval SEC  Seconds between checks while waiting (default: 15)

Exit codes:
  0    ready
  1    blocked: a check failed, no checks exist, a comment has no reply,
       or a reviewer requests changes
  2    usage error
  3    GitHub could not be read
  8    checks are still pending
  127  gh is not installed
EOF
}

usage_error() {
  echo "pr-ready: $*" >&2
  usage >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pr|--repo|-R|--wait|--interval)
      [[ $# -ge 2 ]] || usage_error "$1 requires a value"
      case "$1" in
        --pr) PR="$2" ;;
        --repo|-R) REPO="$2" ;;
        --wait) WAIT_SEC="$2" ;;
        --interval) INTERVAL_SEC="$2" ;;
      esac
      shift 2
      ;;
    -h|--help) usage; exit 0 ;;
    *) usage_error "unknown argument: $1" ;;
  esac
done

[[ "$PR" =~ ^[0-9]+$ ]] || usage_error "--pr must be a number"
[[ "$REPO" =~ ^[^/[:space:]]+/[^/[:space:]]+$ ]] || usage_error "--repo must be OWNER/REPO"
[[ "$WAIT_SEC" =~ ^[0-9]+$ ]] || usage_error "--wait must be a number"
[[ "$INTERVAL_SEC" =~ ^[1-9][0-9]*$ ]] || usage_error "--interval must be a positive number"
command -v gh >/dev/null 2>&1 || { echo "pr-ready: gh (GitHub CLI) is required" >&2; exit 127; }

api() {
  gh api --paginate "repos/$REPO/$1" --jq "$2" || {
    echo "pr-ready: could not read $1" >&2
    exit 3
  }
}

SHA=""
CHECKS=""
CHECK_STATE=""

# Each line of CHECKS is: <pass|pending|fail> <name>
read_checks() {
  local runs statuses
  SHA="$(api "pulls/$PR" '.head.sha')"
  runs="$(api "commits/$SHA/check-runs" '.check_runs[] | (if .status != "completed" then "pending" elif (.conclusion | IN("success", "neutral", "skipped")) then "pass" else "fail" end) + " " + .name')"
  statuses="$(api "commits/$SHA/status" '.statuses[] | (if .state == "success" then "pass" elif .state == "pending" then "pending" else "fail" end) + " " + .context')"
  CHECKS="$(printf '%s\n%s\n' "$runs" "$statuses" | sed '/^$/d' | sort -u)"
  if grep -q '^fail ' <<<"$CHECKS"; then
    CHECK_STATE=fail
  elif [[ -z "$CHECKS" ]]; then
    CHECK_STATE=none
  elif grep -q '^pending ' <<<"$CHECKS"; then
    CHECK_STATE=pending
  else
    CHECK_STATE=pass
  fi
}

waited=0
read_checks
while [[ "$CHECK_STATE" == pending || "$CHECK_STATE" == none ]] && [[ "$waited" -lt "$WAIT_SEC" ]]; do
  sleep "$INTERVAL_SEC"
  waited=$((waited + INTERVAL_SEC))
  read_checks
done

# A thread is open when its first comment has no reply from anyone else.
COMMENTS="$(api "pulls/$PR/comments" '.[] | [.id, (.in_reply_to_id // 0), .user.login, .path, .html_url] | @tsv')"
OPEN_COMMENTS="$(awk -F'\t' '
  $1 == "" { next }
  $2 == 0 { author[$1] = $3; line[$1] = $4 " (" $3 ") " $5; order[++n] = $1; next }
  { parent[++r] = $2; replier[r] = $3 }
  END {
    for (i = 1; i <= r; i++) if (replier[i] != author[parent[i]]) answered[parent[i]] = 1
    for (i = 1; i <= n; i++) if (!(order[i] in answered)) print line[order[i]]
  }' <<<"$COMMENTS")"

# Only the latest approval, change request, or dismissal from each reviewer counts.
REVIEWS="$(api "pulls/$PR/reviews" '.[] | select(.state != "COMMENTED" and .state != "PENDING") | [.user.login, .state] | @tsv')"
CHANGES="$(awk -F'\t' 'NF { s[$1] = $2 } END { for (u in s) if (s[u] == "CHANGES_REQUESTED") print u }' <<<"$REVIEWS")"

echo "PR: $REPO#$PR at ${SHA:0:7}"
echo "Checks: $CHECK_STATE"
[[ -z "$CHECKS" ]] || sed 's/^/  /' <<<"$CHECKS"
echo "Comments without a reply: $(grep -c . <<<"$OPEN_COMMENTS" || true)"
[[ -z "$OPEN_COMMENTS" ]] || sed 's/^/  /' <<<"$OPEN_COMMENTS"
[[ -z "$CHANGES" ]] || echo "Changes requested by: $(paste -sd ' ' - <<<"$CHANGES")"

if [[ "$CHECK_STATE" == fail || "$CHECK_STATE" == none || -n "$OPEN_COMMENTS" || -n "$CHANGES" ]]; then
  echo "BLOCKED"
  exit 1
fi
if [[ "$CHECK_STATE" == pending ]]; then
  echo "PENDING"
  exit 8
fi
echo "READY"
