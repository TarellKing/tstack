#!/usr/bin/env python3
"""Lint tstack skills: layout, SKILL.md presence, and frontmatter."""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

NAME_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
RESERVED_NAME_PARTS = ("anthropic", "claude")
MAX_NAME_LEN = 64
MAX_DESCRIPTION_LEN = 1024
FRONTMATTER_RE = re.compile(r"\A---\r?\n(.*?)\r?\n---\r?\n?", re.DOTALL)
WHEN_RE = re.compile(r"\buse when\b", re.IGNORECASE)


class LintError(Exception):
    pass


def parse_frontmatter(text: str) -> dict[str, str]:
    """Parse a minimal YAML subset used by SKILL.md frontmatter."""
    if text.startswith("\ufeff"):
        text = text[1:]
    match = FRONTMATTER_RE.match(text)
    if not match:
        raise LintError("SKILL.md must start with YAML frontmatter delimited by ---")

    data: dict[str, str] = {}
    lines = match.group(1).splitlines()
    i = 0
    while i < len(lines):
        raw = lines[i]
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            i += 1
            continue
        if ":" not in raw:
            raise LintError(f"invalid frontmatter line: {raw!r}")
        key, rest = raw.split(":", 1)
        key = key.strip()
        rest = rest.strip()
        if not key:
            raise LintError(f"invalid frontmatter line: {raw!r}")

        if rest in ("|", ">", "|-", ">-", "|+", ">+"):
            block: list[str] = []
            i += 1
            while i < len(lines) and (lines[i].startswith(" ") or lines[i].startswith("\t") or lines[i] == ""):
                block.append(lines[i][2:] if lines[i].startswith("  ") else lines[i].lstrip())
                i += 1
            value = "\n".join(block).strip() if rest.startswith("|") else " ".join(part.strip() for part in block if part.strip())
            data[key] = value
            continue

        data[key] = _unquote(rest)
        i += 1
    return data


def _unquote(value: str) -> str:
    if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
        return value[1:-1]
    return value


def lint_skill(skill_dir: Path, *, require_use_when: bool = True) -> list[str]:
    errors: list[str] = []
    skill_md = skill_dir / "SKILL.md"
    folder = skill_dir.name

    if not NAME_RE.match(folder) or len(folder) > MAX_NAME_LEN:
        errors.append(f"{skill_dir}: folder name must be kebab-case, max {MAX_NAME_LEN} characters")
    if any(part in folder for part in RESERVED_NAME_PARTS):
        errors.append(f"{skill_dir}: folder name must not contain reserved words {RESERVED_NAME_PARTS}")

    if not skill_md.is_file():
        errors.append(f"{skill_dir}: missing SKILL.md")
        return errors

    try:
        text = skill_md.read_text(encoding="utf-8")
    except OSError as exc:
        errors.append(f"{skill_md}: cannot read file ({exc})")
        return errors

    try:
        meta = parse_frontmatter(text)
    except LintError as exc:
        errors.append(f"{skill_md}: {exc}")
        return errors

    name = meta.get("name", "").strip()
    description = meta.get("description", "").strip()

    if not name:
        errors.append(f"{skill_md}: frontmatter missing non-empty name")
    else:
        if name != folder:
            errors.append(f"{skill_md}: name {name!r} does not match folder {folder!r}")
        if not NAME_RE.match(name) or len(name) > MAX_NAME_LEN:
            errors.append(f"{skill_md}: name must be kebab-case, max {MAX_NAME_LEN} characters")
        if any(part in name for part in RESERVED_NAME_PARTS):
            errors.append(f"{skill_md}: name must not contain reserved words {RESERVED_NAME_PARTS}")
        if "<" in name or ">" in name:
            errors.append(f"{skill_md}: name must not contain XML tags")

    if not description:
        errors.append(f"{skill_md}: frontmatter missing non-empty description")
    else:
        if len(description) > MAX_DESCRIPTION_LEN:
            errors.append(
                f"{skill_md}: description is {len(description)} characters (max {MAX_DESCRIPTION_LEN})"
            )
        if "<" in description or ">" in description:
            errors.append(f"{skill_md}: description must not contain XML tags")
        if require_use_when and not WHEN_RE.search(description):
            errors.append(f"{skill_md}: description must say when to use the skill (include 'Use when')")

    return errors


def _skill_dirs(skills_root: Path) -> list[Path]:
    return sorted(path for path in skills_root.iterdir() if path.is_dir() and not path.name.startswith("."))


def lint_skill_tree(skills_root: Path, *, require_use_when: bool, empty_ok: bool = False) -> list[str]:
    errors: list[str] = []
    if not skills_root.is_dir():
        return [f"{skills_root}: missing skills directory"]

    skill_dirs = _skill_dirs(skills_root)
    if not skill_dirs:
        if empty_ok:
            return errors
        errors.append(f"{skills_root}: no skill directories found")
        return errors

    for skill_dir in skill_dirs:
        errors.extend(lint_skill(skill_dir, require_use_when=require_use_when))
    return errors


def lint_vendored_pstack(root: Path) -> list[str]:
    vendor_root = root / "vendor" / "pstack"
    if not vendor_root.exists():
        return [f"{vendor_root}: missing vendored pstack tree"]

    errors: list[str] = []
    license_path = vendor_root / "LICENSE"
    if not license_path.is_file():
        errors.append(f"{license_path}: vendored pstack is missing LICENSE")

    attribution = root / "vendor" / "pstack-upstream.md"
    if not attribution.is_file():
        errors.append(f"{attribution}: missing pstack attribution note")
    else:
        text = attribution.read_text(encoding="utf-8")
        if "Upstream repo" not in text:
            errors.append(f"{attribution}: attribution must record the upstream repo")
        if "Vendored commit" not in text:
            errors.append(f"{attribution}: attribution must record the vendored commit SHA")

    agents_dir = vendor_root / "agents"
    if not agents_dir.is_dir():
        errors.append(f"{agents_dir}: vendored pstack is missing agents/")
    else:
        for required in ("poteto-agent.md", "comment-sicko.md"):
            agent = agents_dir / required
            if not agent.is_file():
                errors.append(f"{agent}: missing agent definition required by pstack skills")

    # Vendored skills keep upstream wording, so do not require the first-party
    # "Use when" phrasing. Still require SKILL.md, name, description, and folder match.
    errors.extend(
        lint_skill_tree(vendor_root / "skills", require_use_when=False)
    )
    return errors


def lint_repo(root: Path) -> list[str]:
    skills_root = root / "skills"
    errors: list[str] = []
    if not skills_root.is_dir():
        return [f"{skills_root}: missing skills/ directory"]

    errors.extend(lint_skill_tree(skills_root, require_use_when=True))
    errors.extend(lint_vendored_pstack(root))
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="repository root (default: parent of scripts/)",
    )
    args = parser.parse_args(argv)
    errors = lint_repo(args.root.resolve())
    if errors:
        print("skill lint failed:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1
    print("skill lint passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
