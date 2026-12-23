#!/usr/bin/env python3
"""Tests for scripts/lint-skills.py."""

from __future__ import annotations

import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location("lint_skills", ROOT / "scripts" / "lint-skills.py")
assert SPEC and SPEC.loader
lint_skills = importlib.util.module_from_spec(SPEC)
sys.modules["lint_skills"] = lint_skills
SPEC.loader.exec_module(lint_skills)


def write_skill(root: Path, folder: str, body: str, *, parent: str = "skills") -> Path:
    skill_dir = root / parent / folder
    skill_dir.mkdir(parents=True)
    (skill_dir / "SKILL.md").write_text(body, encoding="utf-8")
    return skill_dir


def write_vendored_pstack(root: Path, folder: str, body: str) -> None:
    write_skill(root, folder, body, parent="vendor/pstack/skills")
    agents = root / "vendor" / "pstack" / "agents"
    agents.mkdir(parents=True, exist_ok=True)
    (agents / "poteto-agent.md").write_text("# poteto-agent\n", encoding="utf-8")
    (agents / "comment-sicko.md").write_text("# comment-sicko\n", encoding="utf-8")
    (root / "vendor" / "pstack" / "LICENSE").write_text("MIT License\n", encoding="utf-8")
    (root / "vendor" / "pstack-upstream.md").write_text(
        "Upstream repo: https://github.com/cursor/plugins.git\nVendored commit: `abc123`\n",
        encoding="utf-8",
    )


VALID = """---
name: demo-skill
description: Does a demo thing. Use when testing the linter.
---

# Demo
"""


class LintSkillsTest(unittest.TestCase):
    def test_repo_skill_passes(self) -> None:
        errors = lint_skills.lint_repo(ROOT)
        self.assertEqual(errors, [])

    def test_valid_temp_skill_passes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(root, "demo-skill", VALID)
            write_vendored_pstack(
                root,
                "demo-pstack",
                """---
name: demo-pstack
description: Demo vendored skill.
---
""",
            )
            self.assertEqual(lint_skills.lint_repo(root), [])

    def test_missing_skill_md_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "skills" / "demo-skill").mkdir(parents=True)
            write_vendored_pstack(
                root,
                "demo-pstack",
                """---
name: demo-pstack
description: Demo vendored skill.
---
""",
            )
            errors = lint_skills.lint_repo(root)
            self.assertTrue(any("missing SKILL.md" in error for error in errors))

    def test_name_must_match_folder(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(
                root,
                "demo-skill",
                VALID.replace("name: demo-skill", "name: other-skill"),
            )
            write_vendored_pstack(
                root,
                "demo-pstack",
                """---
name: demo-pstack
description: Demo vendored skill.
---
""",
            )
            errors = lint_skills.lint_repo(root)
            self.assertTrue(any("does not match folder" in error for error in errors))

    def test_missing_frontmatter_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(root, "demo-skill", "# no frontmatter\n")
            write_vendored_pstack(
                root,
                "demo-pstack",
                """---
name: demo-pstack
description: Demo vendored skill.
---
""",
            )
            errors = lint_skills.lint_repo(root)
            self.assertTrue(any("YAML frontmatter" in error for error in errors))

    def test_description_must_say_when(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(
                root,
                "demo-skill",
                """---
name: demo-skill
description: Does a demo thing.
---
""",
            )
            write_vendored_pstack(
                root,
                "demo-pstack",
                """---
name: demo-pstack
description: Demo vendored skill.
---
""",
            )
            errors = lint_skills.lint_repo(root)
            self.assertTrue(any("Use when" in error for error in errors))

    def test_vendored_skill_may_omit_use_when(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(root, "demo-skill", VALID)
            write_vendored_pstack(
                root,
                "principle-prove-it-works",
                """---
name: principle-prove-it-works
description: Verify against the real artifact, not a proxy.
---
""",
            )
            self.assertEqual(lint_skills.lint_repo(root), [])

    def test_first_party_still_requires_use_when_when_vendor_exists(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(
                root,
                "demo-skill",
                """---
name: demo-skill
description: Does a demo thing.
---
""",
            )
            write_vendored_pstack(
                root,
                "principle-prove-it-works",
                """---
name: principle-prove-it-works
description: Verify against the real artifact, not a proxy.
---
""",
            )
            errors = lint_skills.lint_repo(root)
            self.assertTrue(any("Use when" in error for error in errors))

    def test_vendored_skill_still_needs_matching_name(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_skill(root, "demo-skill", VALID)
            write_vendored_pstack(
                root,
                "principle-prove-it-works",
                """---
name: other-name
description: Verify against the real artifact, not a proxy.
---
""",
            )
            errors = lint_skills.lint_repo(root)
            self.assertTrue(any("does not match folder" in error for error in errors))

    def test_folded_description_parses(self) -> None:
        meta = lint_skills.parse_frontmatter(
            """---
name: demo-skill
description: >
  Does a demo thing.
  Use when testing folded YAML.
---
"""
        )
        self.assertEqual(meta["name"], "demo-skill")
        self.assertIn("Use when", meta["description"])


if __name__ == "__main__":
    unittest.main()
