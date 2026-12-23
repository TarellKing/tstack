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
description: Demo snapshot skill.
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
mkdir -p "$FAKE/scripts" "$FAKE/skills/ship-and-verify" "$FAKE/pstack"
cp "$SCRIPT" "$FAKE/scripts/sync-pstack.sh"
echo "keep-me" >"$FAKE/skills/ship-and-verify/SKILL.md"
echo "stale-snapshot" >"$FAKE/pstack/stale.txt"
echo "keep-readme" >"$FAKE/README.md"

export PSTACK_UPSTREAM_URL="$UPSTREAM"
export PSTACK_UPSTREAM_PATH="pstack"

bash "$FAKE/scripts/sync-pstack.sh" HEAD

[[ -f "$FAKE/pstack/LICENSE" ]] || fail "LICENSE was not copied into the snapshot"
[[ -f "$FAKE/pstack/skills/demo-pstack/SKILL.md" ]] || fail "skill was not copied into the snapshot"
[[ -f "$FAKE/pstack/agents/poteto-agent.md" ]] || fail "agent was not copied into the snapshot"
[[ -f "$FAKE/pstack/UPSTREAM.md" ]] || fail "UPSTREAM.md was not written"
grep -q "$SHA1" "$FAKE/pstack/UPSTREAM.md" || fail "attribution missing first SHA"
grep -q "keep-me" "$FAKE/skills/ship-and-verify/SKILL.md" || fail "sync touched first-party skills"
grep -q "keep-readme" "$FAKE/README.md" || fail "sync touched files outside pstack/"
[[ ! -f "$FAKE/pstack/stale.txt" ]] || fail "sync should replace the previous pstack snapshot"

# Second run is idempotent.
bash "$FAKE/scripts/sync-pstack.sh" HEAD
grep -q "$SHA1" "$FAKE/pstack/UPSTREAM.md" || fail "second sync lost SHA"
[[ "$(find "$FAKE/pstack/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" == "1" ]] || fail "second sync changed skill count"

# Upstream change is picked up, first-party skills still untouched.
echo "# updated" >>"$UPSTREAM/pstack/skills/demo-pstack/SKILL.md"
git -C "$UPSTREAM" add .
git -C "$UPSTREAM" commit -q -m "update skill"
SHA2="$(git -C "$UPSTREAM" rev-parse HEAD)"
bash "$FAKE/scripts/sync-pstack.sh" HEAD
grep -q "$SHA2" "$FAKE/pstack/UPSTREAM.md" || fail "attribution not updated to new SHA"
grep -q "# updated" "$FAKE/pstack/skills/demo-pstack/SKILL.md" || fail "updated skill content missing"
grep -q "keep-me" "$FAKE/skills/ship-and-verify/SKILL.md" || fail "second content sync touched first-party skills"

echo "sync-pstack tests passed"
