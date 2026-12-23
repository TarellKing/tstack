#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/skills/ship-and-verify/wait-for-ci.sh"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_exit() {
  local expected="$1"
  shift
  local output
  local actual
  set +e
  output="$("$@" 2>&1)"
  actual=$?
  set -e
  LAST_OUTPUT="$output"
  if [[ "$actual" -ne "$expected" ]]; then
    fail "expected exit ${expected}, got ${actual}: $*
${output}"
  fi
}

chmod +x "$SCRIPT"

# Help succeeds and does not require gh.
assert_exit 0 "$SCRIPT" --help

# Unknown flags are usage errors.
assert_exit 2 "$SCRIPT" --nope

# Missing gh is a clear error. Hide every gh binary from PATH.
NO_GH_BIN="$WORKDIR/no-gh-bin"
mkdir -p "$NO_GH_BIN"
assert_exit 127 env PATH="$NO_GH_BIN" /bin/bash "$SCRIPT" --pr 1

MOCK_BIN="$WORKDIR/bin"
mkdir -p "$MOCK_BIN"
cat >"$MOCK_BIN/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
log="${MOCK_LOG:-/dev/null}"
printf '%s\n' "$*" >>"$log"

# Drop leading -R/--repo pairs.
while [[ $# -gt 0 ]]; do
  case "$1" in
    -R|--repo)
      shift 2
      ;;
    *)
      break
      ;;
  esac
done

cmd="${1:-}"
sub="${2:-}"

if [[ "$cmd" == "pr" && "$sub" == "view" ]]; then
  if [[ "${MOCK_PR_VIEW:-}" == "none" ]]; then
    exit 1
  fi
  echo "${MOCK_PR_NUMBER:-7}"
  exit 0
fi

if [[ "$cmd" == "pr" && "$sub" == "checks" ]]; then
  if [[ " $* " == *" --watch "* ]]; then
    echo "watching checks"
    exit "${MOCK_WATCH_EXIT:-0}"
  fi
  if [[ "${MOCK_CHECKS_STATE:-ready}" == "missing" ]]; then
    echo "no checks reported" >&2
    exit 1
  fi
  if [[ "${MOCK_CHECKS_STATE:-ready}" == "late" && ! -e "$MOCK_LATE_MARKER" ]]; then
    touch "$MOCK_LATE_MARKER"
    echo "no checks reported" >&2
    exit 1
  fi
  echo "lint  pass"
  if [[ "${MOCK_CHECKS_STATE:-ready}" == "pending" ]]; then
    exit 8
  fi
  if [[ "${MOCK_CHECKS_STATE:-ready}" == "fail" ]]; then
    exit 1
  fi
  exit 0
fi

if [[ "$cmd" == "run" && "$sub" == "list" ]]; then
  if [[ "${MOCK_RUN_LIST:-ready}" == "missing" ]]; then
    exit 0
  fi
  echo "${MOCK_RUN_ID:-99}"
  exit 0
fi

if [[ "$cmd" == "run" && "$sub" == "watch" ]]; then
  echo "watching run $3"
  exit "${MOCK_WATCH_EXIT:-0}"
fi

echo "unexpected mock gh invocation: $cmd $sub" >&2
exit 1
EOF
chmod +x "$MOCK_BIN/gh"

export PATH="$MOCK_BIN:$PATH"
export MOCK_LOG="$WORKDIR/gh.log"

# Successful PR watch.
: >"$MOCK_LOG"
assert_exit 0 "$SCRIPT" --pr 7 --timeout 5 --appear-wait 2 --interval 1
grep -q "pr checks 7 --watch --fail-fast --interval 1" "$MOCK_LOG" || fail "did not watch PR checks"

# Failed PR watch is a failure.
assert_exit 1 env MOCK_WATCH_EXIT=1 "$SCRIPT" --pr 7 --timeout 5 --appear-wait 2 --interval 1

# Pending checks still count as present, then watch runs.
: >"$MOCK_LOG"
assert_exit 0 env MOCK_CHECKS_STATE=pending "$SCRIPT" --pr 7 --timeout 5 --appear-wait 2 --interval 1
grep -q -- "--watch" "$MOCK_LOG" || fail "pending checks should still be watched"

# Missing checks fail with a message once the appear wait runs out.
assert_exit 1 env MOCK_CHECKS_STATE=missing "$SCRIPT" --pr 7 --timeout 5 --appear-wait 0 --interval 1
grep -q "no CI checks appeared" <<<"$LAST_OUTPUT" || fail "missing checks should explain the failure"

# Checks that appear after the first look are still watched.
: >"$MOCK_LOG"
assert_exit 0 env MOCK_CHECKS_STATE=late MOCK_LATE_MARKER="$WORKDIR/late" "$SCRIPT" --pr 7 --timeout 5 --appear-wait 4 --interval 1
grep -q -- "--watch" "$MOCK_LOG" || fail "late checks should be watched"

# Explicit run id uses gh run watch.
: >"$MOCK_LOG"
assert_exit 0 "$SCRIPT" --run 99 --timeout 5 --interval 1
grep -q "run watch 99 --exit-status --interval 1" "$MOCK_LOG" || fail "did not watch the requested run"

# Default path uses the current PR when gh pr view works.
: >"$MOCK_LOG"
assert_exit 0 "$SCRIPT" --timeout 5 --appear-wait 2 --interval 1
grep -q "pr checks 7 --watch" "$MOCK_LOG" || fail "default path should watch the current PR"

# Repo flag is forwarded.
: >"$MOCK_LOG"
assert_exit 0 "$SCRIPT" --pr 3 --repo example/repo --timeout 5 --appear-wait 2 --interval 1
grep -q -- "-R example/repo pr checks 3" "$MOCK_LOG" || fail "repo flag was not forwarded"

echo "wait-for-ci tests passed"
