#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python3 scripts/lint-skills.py
python3 tests/test_lint_skills.py
bash tests/test_wait_for_ci.sh
bash tests/test_pr_ready.sh
bash tests/test_sync_pstack.sh

echo "all tests passed"
