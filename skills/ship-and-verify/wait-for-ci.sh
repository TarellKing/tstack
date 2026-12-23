#!/usr/bin/env bash
# Wait for GitHub CI to finish without a chat-side poll loop.
# Prefers `gh pr checks --watch` for a PR, otherwise `gh run watch`.
set -euo pipefail

TIMEOUT_SEC=3600
APPEAR_WAIT_SEC=90
INTERVAL_SEC=10
PR=""
RUN_ID=""
BRANCH=""
REPO_ARGS=()

usage() {
  cat <<'EOF'
Usage: wait-for-ci.sh [options]

Wait for GitHub CI using the GitHub CLI. Defaults to the pull request for the
current branch; if none exists, watches the latest workflow run on this branch.

Options:
  --pr NUMBER         Watch checks for this pull request
  --run ID            Watch a specific workflow run
  --branch NAME       Watch the latest run on this branch
  --timeout SEC       Give up after this many seconds (default: 3600)
  --appear-wait SEC   Wait this long for checks to appear (default: 90)
  --interval SEC      Refresh interval for gh watch mode (default: 10)
  -R, --repo OWNER/REPO
                      Pass through to gh
  -h, --help          Show this help

Exit codes:
  0    CI completed successfully
  1    CI failed, timed out, or checks never appeared
  2    usage error
  127  gh is not installed
EOF
}

die() {
  echo "wait-for-ci: $*" >&2
  exit 1
}

usage_error() {
  echo "wait-for-ci: $*" >&2
  usage >&2
  exit 2
}

need_gh() {
  if ! command -v gh >/dev/null 2>&1; then
    echo "wait-for-ci: gh (GitHub CLI) is required" >&2
    exit 127
  fi
}

is_uint() {
  [[ "${1:-}" =~ ^[0-9]+$ ]]
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pr)
      [[ $# -ge 2 ]] || usage_error "--pr requires a value"
      PR="$2"
      shift 2
      ;;
    --run)
      [[ $# -ge 2 ]] || usage_error "--run requires a value"
      RUN_ID="$2"
      shift 2
      ;;
    --branch)
      [[ $# -ge 2 ]] || usage_error "--branch requires a value"
      BRANCH="$2"
      shift 2
      ;;
    --timeout)
      [[ $# -ge 2 ]] || usage_error "--timeout requires a value"
      TIMEOUT_SEC="$2"
      shift 2
      ;;
    --appear-wait)
      [[ $# -ge 2 ]] || usage_error "--appear-wait requires a value"
      APPEAR_WAIT_SEC="$2"
      shift 2
      ;;
    --interval)
      [[ $# -ge 2 ]] || usage_error "--interval requires a value"
      INTERVAL_SEC="$2"
      shift 2
      ;;
    -R|--repo)
      [[ $# -ge 2 ]] || usage_error "--repo requires a value"
      REPO_ARGS+=(-R "$2")
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage_error "unknown argument: $1"
      ;;
  esac
done

is_uint "$TIMEOUT_SEC" || usage_error "--timeout must be a non-negative integer"
is_uint "$APPEAR_WAIT_SEC" || usage_error "--appear-wait must be a non-negative integer"
is_uint "$INTERVAL_SEC" || usage_error "--interval must be a positive integer"
[[ "$INTERVAL_SEC" -gt 0 ]] || usage_error "--interval must be a positive integer"

need_gh

gh_cmd() {
  gh "${REPO_ARGS[@]}" "$@"
}

# Run a command with a timeout. Returns 124 on timeout (same convention as timeout(1)).
run_with_timeout() {
  local timeout_sec="$1"
  shift
  "$@" &
  local pid=$!
  local elapsed=0
  while kill -0 "$pid" 2>/dev/null; do
    if [[ "$elapsed" -ge "$timeout_sec" ]]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done
  wait "$pid"
}

current_branch() {
  git rev-parse --abbrev-ref HEAD 2>/dev/null || true
}

detect_pr() {
  if [[ -n "$PR" ]]; then
    return 0
  fi
  if [[ -n "$RUN_ID" || -n "$BRANCH" ]]; then
    return 0
  fi
  local detected
  detected="$(gh_cmd pr view --json number --jq .number 2>/dev/null || true)"
  if [[ -n "$detected" ]]; then
    PR="$detected"
  fi
}

checks_exist_for_pr() {
  local target="$1"
  local output
  local status=0
  # Do not toggle errexit here. The caller turns it off to read our return code.
  output="$(gh_cmd pr checks "$target" 2>&1)" || status=$?
  if grep -qiE 'no checks|no required checks' <<<"$output"; then
    return 1
  fi
  # 0 = passing, 1 = failing, 8 = pending. All mean checks exist.
  if [[ "$status" -eq 0 || "$status" -eq 1 || "$status" -eq 8 ]]; then
    return 0
  fi
  # Other errors (auth, missing PR) should surface immediately.
  echo "$output" >&2
  return 2
}

latest_run_id() {
  local branch="$1"
  gh_cmd run list --branch "$branch" --limit 1 --json databaseId --jq '.[0].databaseId // empty'
}

wait_for_pr_checks() {
  local target="$1"
  local waited=0
  local exists_status=0
  echo "wait-for-ci: waiting for checks on PR ${target}"
  while true; do
    set +e
    checks_exist_for_pr "$target"
    exists_status=$?
    set -e
    if [[ "$exists_status" -eq 0 ]]; then
      break
    fi
    if [[ "$exists_status" -eq 2 ]]; then
      die "could not read checks for PR ${target}"
    fi
    if [[ "$waited" -ge "$APPEAR_WAIT_SEC" ]]; then
      die "no CI checks appeared for PR ${target} after ${APPEAR_WAIT_SEC}s"
    fi
    sleep 2
    waited=$((waited + 2))
  done

  echo "wait-for-ci: watching PR ${target} (timeout ${TIMEOUT_SEC}s)"
  set +e
  run_with_timeout "$TIMEOUT_SEC" gh_cmd pr checks "$target" --watch --fail-fast --interval "$INTERVAL_SEC"
  local status=$?
  set -e
  if [[ "$status" -eq 124 ]]; then
    die "timed out after ${TIMEOUT_SEC}s waiting for PR ${target}"
  fi
  if [[ "$status" -ne 0 ]]; then
    die "CI failed for PR ${target} (exit ${status})"
  fi
  echo "wait-for-ci: PR ${target} checks passed"
}

wait_for_run() {
  local run_id="$1"
  echo "wait-for-ci: watching run ${run_id} (timeout ${TIMEOUT_SEC}s)"
  set +e
  run_with_timeout "$TIMEOUT_SEC" gh_cmd run watch "$run_id" --exit-status --interval "$INTERVAL_SEC"
  local status=$?
  set -e
  if [[ "$status" -eq 124 ]]; then
    die "timed out after ${TIMEOUT_SEC}s waiting for run ${run_id}"
  fi
  if [[ "$status" -ne 0 ]]; then
    die "CI failed for run ${run_id} (exit ${status})"
  fi
  echo "wait-for-ci: run ${run_id} passed"
}

wait_for_branch_run() {
  local branch="$1"
  local waited=0
  local run_id=""
  echo "wait-for-ci: waiting for a workflow run on branch ${branch}"
  while true; do
    run_id="$(latest_run_id "$branch" || true)"
    if [[ -n "$run_id" ]]; then
      break
    fi
    if [[ "$waited" -ge "$APPEAR_WAIT_SEC" ]]; then
      die "no workflow runs appeared for branch ${branch} after ${APPEAR_WAIT_SEC}s"
    fi
    sleep 2
    waited=$((waited + 2))
  done
  wait_for_run "$run_id"
}

detect_pr

if [[ -n "$RUN_ID" ]]; then
  wait_for_run "$RUN_ID"
elif [[ -n "$PR" ]]; then
  wait_for_pr_checks "$PR"
else
  if [[ -z "$BRANCH" ]]; then
    BRANCH="$(current_branch)"
  fi
  [[ -n "$BRANCH" && "$BRANCH" != "HEAD" ]] || die "could not determine branch; pass --pr, --run, or --branch"
  wait_for_branch_run "$BRANCH"
fi
