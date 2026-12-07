#!/usr/bin/env python3
"""Pick the build number (versionCode / CFBundleVersion) for a Jenkins build.

Shared by every app pipeline. Reads what ci/store_check.rb found in Google Play and App Store Connect
and decides:
  - BUILD_NUMBER_OVERRIDE set      -> that number
  - otherwise, AUTO_BUILD_NUMBER   -> the highest of: the number in the code, Play's highest + 1,
                                      App Store Connect's highest + 1 (stores that could be read)
  - otherwise                      -> the number in the code
Then it stops the build before any build minute is spent when an upload is asked for and the store
already has that number, or (App Store) the version is not above the live one.

Env: REPO_CODE, VERSION_NAME, BUILD_NUMBER_OVERRIDE, AUTO_BUILD_NUMBER, DEPLOY_PLAY, DEPLOY_APP_STORE,
     STORE_FILE (KEY=value output of store_check.rb), OUT_FILE.
Writes BUILD_CODE=<n> and BUILD_NOTE=<one line> to OUT_FILE. Exit 2 = blocked (reason on stderr and
in BUILD_NOTE).
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

EXIT_BLOCKED = 2


def read_kv(path: str) -> dict[str, str]:
    values: dict[str, str] = {}
    if path and Path(path).is_file():
        for line in Path(path).read_text(encoding="utf-8").splitlines():
            key, sep, value = line.partition("=")
            if sep:
                values[key.strip()] = value.strip()
    return values


def as_int(text: str, default: int = 0) -> int:
    try:
        return int(str(text).strip())
    except ValueError:
        return default


def number_list(text: str) -> set[int]:
    return {as_int(part) for part in str(text).split(",") if part.strip().isdigit()}


def version_tuple(text: str) -> tuple[int, ...]:
    return tuple(as_int(part) for part in str(text).split(".") if part.strip())


def decide(env: dict[str, str], store: dict[str, str]) -> tuple[str, str, bool]:
    """Returns (build_code, note, blocked)."""
    repo_code = env.get("REPO_CODE", "").strip()
    override = env.get("BUILD_NUMBER_OVERRIDE", "").strip()
    auto = env.get("AUTO_BUILD_NUMBER", "true").lower() == "true"
    deploy_play = env.get("DEPLOY_PLAY", "false").lower() == "true"
    deploy_app_store = env.get("DEPLOY_APP_STORE", "false").lower() == "true"
    version = env.get("VERSION_NAME", "").strip()

    play_checked = store.get("PLAY_CHECKED") == "true"
    asc_checked = store.get("ASC_CHECKED") == "true"
    play_used = number_list(store.get("PLAY_USED", ""))
    asc_version_used = number_list(store.get("ASC_VERSION_USED", ""))

    notes: list[str] = []
    if override:
        code = override
        notes.append(f"Build number {code} set by hand")
    elif auto and (play_checked or asc_checked):
        candidates = {"the code": as_int(repo_code)}
        if play_checked:
            candidates["Google Play"] = as_int(store.get("PLAY_MAX", "0")) + 1
        if asc_checked:
            candidates["App Store Connect"] = as_int(store.get("ASC_MAX", "0")) + 1
        code = str(max(candidates.values()))
        seen = []
        if play_checked:
            seen.append(f"Play has up to {store.get('PLAY_MAX', '0')}")
        if asc_checked:
            seen.append(f"App Store Connect up to {store.get('ASC_MAX', '0')}")
        notes.append(f"Build number {code} picked automatically (code has {repo_code}, {', '.join(seen)})")
    else:
        code = repo_code
        reason = "auto off" if not auto else "stores not readable"
        notes.append(f"Build number {code} from the code ({reason})")

    problems: list[str] = []
    code_int = as_int(code, -1)
    if deploy_play and play_checked and code_int in play_used:
        problems.append(f"Google Play already has versionCode {code}; leave the build number empty to pick the next free one")
    if deploy_app_store and asc_checked:
        if code_int in asc_version_used:
            problems.append(f"App Store Connect already has {version} ({code}); use a higher build number")
        live = store.get("ASC_LIVE_VERSION", "")
        if live and version and version_tuple(version) <= version_tuple(live):
            problems.append(f"App Store already has {live} live; raise the version above {live} before uploading {version}")
    if deploy_app_store and not asc_checked:
        notes.append(f"App Store numbers not checked ({store.get('ASC_NOTE') or 'no key'})")
    if deploy_play and not play_checked:
        notes.append(f"Play numbers not checked ({store.get('PLAY_NOTE') or 'no key'})")

    if problems:
        return code, "; ".join(problems), True
    return code, "; ".join(notes), False


def main() -> int:
    env = dict(os.environ)
    store = read_kv(env.get("STORE_FILE", ""))
    code, note, blocked = decide(env, store)
    out = env.get("OUT_FILE", "")
    if out:
        Path(out).write_text(f"BUILD_CODE={code}\nBUILD_NOTE={note}\n", encoding="utf-8")
    print(f"BUILD_CODE={code}")
    print(f"BUILD_NOTE={note}")
    if blocked:
        print(f"Stopped before building: {note}", file=sys.stderr)
        return EXIT_BLOCKED
    return 0


if __name__ == "__main__":
    sys.exit(main())
