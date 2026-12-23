#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/skills/ship-and-verify/pr-ready.sh"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR:?}"' EXIT

command -v jq >/dev/null || { echo "FAIL: jq is required for these tests" >&2; exit 1; }

# The mock serves JSON files and applies the real --jq filter to them.
mkdir -p "$WORKDIR/bin" "$WORKDIR/data"
cat >"$WORKDIR/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
path="$3"
filter="$5"
if [[ -n "${MOCK_FAIL:-}" ]]; then
  echo "HTTP 403" >&2
  exit 1
fi
case "$path" in
  */check-runs) file=runs ;;
  */status) file=status ;;
  */comments) file=comments ;;
  */reviews) file=reviews ;;
  *) file=pull ;;
esac
jq -r "$filter" "$MOCK_DIR/$file"
# The next read of the checks sees the finished run.
if [[ "$file" == runs && -e "$MOCK_DIR/runs.next" ]]; then
  mv "$MOCK_DIR/runs.next" "$MOCK_DIR/runs"
fi
EOF
chmod +x "$WORKDIR/bin/gh"
export PATH="$WORKDIR/bin:$PATH" MOCK_DIR="$WORKDIR/data"

runs() { printf '{"check_runs":[%s]}' "$1" >"$MOCK_DIR/${2:-runs}"; }
PASS='{"name":"ci","status":"completed","conclusion":"success"}'
BAD='{"name":"ci","status":"completed","conclusion":"failure"}'
BUSY='{"name":"review","status":"in_progress","conclusion":null}'
comment() {
  printf '{"id":%s,"in_reply_to_id":%s,"user":{"login":"%s"},"path":"a.txt","html_url":"https://example.com/%s"}' "$1" "$2" "$3" "$1"
}

reset() {
  echo '{"head":{"sha":"abcdef1234"}}' >"$MOCK_DIR/pull"
  runs "$PASS"
  echo '{"statuses":[]}' >"$MOCK_DIR/status"
  echo '[]' >"$MOCK_DIR/comments"
  echo '[]' >"$MOCK_DIR/reviews"
}

expect() {
  local want="$1" text="$2" out got=0
  shift 2
  out="$("$SCRIPT" --pr 7 --repo o/r "$@" 2>&1)" || got=$?
  if [[ "$got" -ne "$want" ]] || ! grep -q "$text" <<<"$out"; then
    echo "FAIL: wanted exit $want and '$text', got exit $got: $out" >&2
    exit 1
  fi
}

reset; expect 0 '^READY'
reset; runs "$BAD"; expect 1 'fail ci'
reset; runs ''; expect 1 'Checks: none'
reset; runs "$PASS,$BUSY"; expect 8 '^PENDING'
reset; runs "$BUSY"; runs "$PASS" runs.next; expect 0 '^READY' --wait 3 --interval 1
reset; echo '{"statuses":[{"context":"old-ci","state":"failure"}]}' >"$MOCK_DIR/status"; expect 1 'fail old-ci'

# Passing checks do not hide an unanswered comment.
reset; echo "[$(comment 1 null bot)]" >"$MOCK_DIR/comments"; expect 1 'reply: 1'
reset; echo "[$(comment 1 null bot),$(comment 2 1 bot)]" >"$MOCK_DIR/comments"; expect 1 'reply: 1'
reset; echo "[$(comment 1 null bot),$(comment 2 1 owner)]" >"$MOCK_DIR/comments"; expect 0 'reply: 0'

# A later comment does not clear a change request. An approval does.
reset; echo '[{"user":{"login":"amy"},"state":"CHANGES_REQUESTED"},{"user":{"login":"amy"},"state":"COMMENTED"}]' >"$MOCK_DIR/reviews"; expect 1 'requested by: amy'
reset; echo '[{"user":{"login":"amy"},"state":"CHANGES_REQUESTED"},{"user":{"login":"amy"},"state":"APPROVED"}]' >"$MOCK_DIR/reviews"; expect 0 '^READY'

# An API error is not reported as a CI failure.
reset; export MOCK_FAIL=1; expect 3 'could not read'; unset MOCK_FAIL
expect 2 'must be a number' --wait soon

echo "pr-ready tests passed"
