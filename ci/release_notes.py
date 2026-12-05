#!/usr/bin/env python3
"""Write store release notes ("What's new") for a Jenkins build. Shared by every app pipeline.

Uses, in this order:
  1. --from-file FILE, when it exists and is not empty (an app's own changelog, e.g. changelog.json output)
  2. the commit subjects since the last release tag matching --tag-prefix (see tag_release.sh)
  3. the last few commit subjects, when there is no such tag yet
CI, chore, docs, test and merge commits are left out; "feat: x" becomes "x".

  python3 ci/release_notes.py --tag-prefix ykc- --out build/ci/release_notes.txt [--from-file F]
  python3 ci/release_notes.py ... --play-dir build/ci/play-metadata --language en-US --code 38

--play-dir also writes <dir>/<language>/changelogs/<code>.txt, the layout fastlane supply uploads.
Google Play allows 500 characters per language; the notes are cut to fit.
"""
from __future__ import annotations

import argparse
import re
import subprocess
from pathlib import Path

PLAY_LIMIT = 500
MAX_LINES = 8
FALLBACK_COMMITS = 10
SKIP_TYPES = re.compile(r"^(ci|chore|docs|test|build|style|refactor)(\(.*?\))?!?:", re.IGNORECASE)
TYPE_PREFIX = re.compile(r"^[a-z]+(\(.*?\))?!?:\s*", re.IGNORECASE)


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], capture_output=True, text=True, check=False)
    return result.stdout.strip() if result.returncode == 0 else ""


def commit_subjects(tag_prefix: str) -> list[str]:
    last_tag = git("describe", "--tags", "--abbrev=0", f"--match={tag_prefix}*") if tag_prefix else ""
    if last_tag:
        log = git("log", "--no-merges", "--format=%s", f"{last_tag}..HEAD")
    else:
        log = git("log", "--no-merges", "--format=%s", f"-{FALLBACK_COMMITS}")
    return [line for line in log.splitlines() if line.strip()]


def to_notes(subjects: list[str]) -> list[str]:
    notes = []
    for subject in subjects:
        if SKIP_TYPES.match(subject) or subject.lower().startswith("merge "):
            continue
        text = TYPE_PREFIX.sub("", subject).strip()
        if text:
            notes.append("• " + text[0].upper() + text[1:])
    return notes[:MAX_LINES]


def fit(lines: list[str], limit: int = PLAY_LIMIT) -> str:
    out: list[str] = []
    for line in lines:
        candidate = "\n".join(out + [line])
        if len(candidate) > limit:
            break
        out.append(line)
    return "\n".join(out) if out else (lines[0][: limit - 1] + "…" if lines else "")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag-prefix", default="")
    parser.add_argument("--out", required=True)
    parser.add_argument("--from-file", default="")
    parser.add_argument("--play-dir", default="")
    parser.add_argument("--language", default="en-US")
    parser.add_argument("--code", default="")
    args = parser.parse_args()

    source = Path(args.from_file) if args.from_file else None
    if source and source.is_file() and source.read_text(encoding="utf-8").strip():
        lines = [line.rstrip() for line in source.read_text(encoding="utf-8").splitlines() if line.strip()]
    else:
        lines = to_notes(commit_subjects(args.tag_prefix))
    notes = fit(lines) or "Bug fixes and improvements."

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(notes + "\n", encoding="utf-8")
    if args.play_dir and args.code:
        play_file = Path(args.play_dir) / (args.language or "en-US") / "changelogs" / f"{args.code}.txt"
        play_file.parent.mkdir(parents=True, exist_ok=True)
        play_file.write_text(notes + "\n", encoding="utf-8")
    print(notes)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
