#!/usr/bin/env bash
# Re-pull the public pstack plugin into vendor/pstack at a given upstream ref.
# Leaves skills/ (Tarell's own skills) untouched.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REF="${1:-main}"
UPSTREAM_URL="${PSTACK_UPSTREAM_URL:-https://github.com/cursor/plugins.git}"
UPSTREAM_PATH="${PSTACK_UPSTREAM_PATH:-pstack}"
DEST="$ROOT/vendor/pstack"
ATTR="$ROOT/vendor/pstack-upstream.md"

usage() {
  cat <<'EOF'
Usage: scripts/sync-pstack.sh [ref]

Clone cursor/plugins (or PSTACK_UPSTREAM_URL), check out [ref] (default: main),
and replace vendor/pstack with the upstream pstack/ tree. Records the resolved
commit SHA in vendor/pstack-upstream.md. Does not modify skills/.

Environment:
  PSTACK_UPSTREAM_URL    Git URL (default: https://github.com/cursor/plugins.git)
  PSTACK_UPSTREAM_PATH   Path inside that repo (default: pstack)
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ "$DEST" != "$ROOT/vendor/pstack" ]]; then
  echo "sync-pstack: refusing to write outside vendor/pstack" >&2
  exit 1
fi

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "sync-pstack: $1 is required" >&2
    exit 127
  }
}

need git
need cp
need rm
need mkdir

TMP="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT

echo "sync-pstack: fetching ${UPSTREAM_URL} at ${REF}"
if ! git clone --quiet --filter=blob:none --sparse "$UPSTREAM_URL" "$TMP/repo"; then
  rm -rf "$TMP/repo"
  git clone --quiet "$UPSTREAM_URL" "$TMP/repo"
fi
git -C "$TMP/repo" sparse-checkout set "$UPSTREAM_PATH" >/dev/null 2>&1 || true
git -C "$TMP/repo" fetch --quiet --depth 1 origin "$REF"
git -C "$TMP/repo" checkout --quiet --detach FETCH_HEAD

SRC="$TMP/repo/$UPSTREAM_PATH"
if [[ ! -d "$SRC/skills" ]]; then
  echo "sync-pstack: ${UPSTREAM_PATH}/skills missing at ${REF}" >&2
  exit 1
fi
if [[ ! -f "$SRC/LICENSE" ]]; then
  echo "sync-pstack: ${UPSTREAM_PATH}/LICENSE missing at ${REF}" >&2
  exit 1
fi

SHA="$(git -C "$TMP/repo" rev-parse HEAD)"
SHORT="$(git -C "$TMP/repo" rev-parse --short HEAD)"

mkdir -p "$ROOT/vendor"
rm -rf "$DEST"
mkdir -p "$DEST"
cp -a "$SRC/." "$DEST/"

SKILL_COUNT="$(find "$DEST/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"

cat >"$ATTR" <<EOF
# Vendored pstack

This tree is a verbatim snapshot of the public pstack plugin. Do not edit files
under \`vendor/pstack/\`; re-run \`scripts/sync-pstack.sh\` instead.

| Field | Value |
| --- | --- |
| Upstream repo | ${UPSTREAM_URL} |
| Upstream path | ${UPSTREAM_PATH} |
| Requested ref | ${REF} |
| Vendored commit | \`${SHA}\` |
| Skill count | ${SKILL_COUNT} |
| License | MIT, see \`vendor/pstack/LICENSE\` |

Homepage: https://github.com/cursor/plugins/tree/${SHORT}/pstack
EOF

echo "sync-pstack: vendored ${SHA} (${SKILL_COUNT} skills) into vendor/pstack"
echo "sync-pstack: left skills/ untouched"
