#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/sync-pstack.sh"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

chmod +x "$SCRIPT"

# Build a tiny fake upstream that looks like cursor/plugins.
UPSTREAM="$WORKDIR/upstream"
mkdir -p "$UPSTREAM/pstack/skills/demo-pstack" "$UPSTREAM/pstack/agents"
cat >"$UPSTREAM/pstack/LICENSE" <<'EOF'
MIT License
EOF
cat >"$UPSTREAM/pstack/skills/demo-pstack/SKILL.md" <<'EOF'
---
name: demo-pstack
description: Demo vendored skill.
---
# Demo
EOF
echo "# poteto" >"$UPSTREAM/pstack/agents/poteto-agent.md"
echo "# sicko" >"$UPSTREAM/pstack/agents/comment-sicko.md"
git -C "$UPSTREAM" init -q
git -C "$UPSTREAM" config user.email "test@example.com"
git -C "$UPSTREAM" config user.name "Test"
git -C "$UPSTREAM" add .
git -C "$UPSTREAM" commit -q -m "seed pstack"
SHA1="$(git -C "$UPSTREAM" rev-parse HEAD)"

# Fake tstack checkout with a first-party skill that must survive sync.
FAKE="$WORKDIR/tstack"
mkdir -p "$FAKE/scripts" "$FAKE/skills/ship-and-verify" "$FAKE/vendor"
cp "$SCRIPT" "$FAKE/scripts/sync-pstack.sh"
echo "keep-me" >"$FAKE/skills/ship-and-verify/SKILL.md"
echo "original-vendor" >"$FAKE/vendor/stale.txt"

export PSTACK_UPSTREAM_URL="$UPSTREAM"
export PSTACK_UPSTREAM_PATH="pstack"

bash "$FAKE/scripts/sync-pstack.sh" HEAD

[[ -f "$FAKE/vendor/pstack/LICENSE" ]] || fail "LICENSE was not vendored"
[[ -f "$FAKE/vendor/pstack/skills/demo-pstack/SKILL.md" ]] || fail "skill was not vendored"
[[ -f "$FAKE/vendor/pstack/agents/poteto-agent.md" ]] || fail "agent was not vendored"
grep -q "$SHA1" "$FAKE/vendor/pstack-upstream.md" || fail "attribution missing first SHA"
grep -q "keep-me" "$FAKE/skills/ship-and-verify/SKILL.md" || fail "sync touched first-party skills"
[[ -f "$FAKE/vendor/stale.txt" ]] || fail "sync should not delete unrelated vendor files"

# Second run is idempotent.
bash "$FAKE/scripts/sync-pstack.sh" HEAD
grep -q "$SHA1" "$FAKE/vendor/pstack-upstream.md" || fail "second sync lost SHA"
[[ "$(find "$FAKE/vendor/pstack/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" == "1" ]] || fail "second sync changed skill count"

# Upstream change is picked up, first-party skills still untouched.
echo "# updated" >>"$UPSTREAM/pstack/skills/demo-pstack/SKILL.md"
git -C "$UPSTREAM" add .
git -C "$UPSTREAM" commit -q -m "update skill"
SHA2="$(git -C "$UPSTREAM" rev-parse HEAD)"
bash "$FAKE/scripts/sync-pstack.sh" HEAD
grep -q "$SHA2" "$FAKE/vendor/pstack-upstream.md" || fail "attribution not updated to new SHA"
grep -q "# updated" "$FAKE/vendor/pstack/skills/demo-pstack/SKILL.md" || fail "updated skill content missing"
grep -q "keep-me" "$FAKE/skills/ship-and-verify/SKILL.md" || fail "second content sync touched first-party skills"

echo "sync-pstack tests passed"
