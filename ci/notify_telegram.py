#!/usr/bin/env python3
"""Send a Jenkins build report to Telegram, with the built files attached.

Shared by every app pipeline (CSI Hymns Android/iOS, YKC One, SXG Companion).
Everything comes from environment variables that the Jenkinsfile passes with
withEnv([...]) for this one call. Do not rely on the Jenkinsfile `environment {}`
block for values that change during the build: Jenkins does not let
`env.X = ...` override a variable declared there.

Required:
  TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID   (from Jenkins credentials)
  BUILD_STATUS                           success | failure | unstable | aborted
Optional:
  APP_NAME, VERSION_NAME, BUILD_CODE, BRANCH, GIT_COMMIT, BUILD_NUMBER, BUILD_URL,
  FAILED_STAGE, FAILURE_REASON,
  ANDROID_RESULT, IOS_RESULT, PLAY_RESULT, APPSTORE_RESULT   (free text, one line each)
  CHANGELOG                              (literal \n allowed)
  NOTES                                  extra report lines (literal \n allowed), e.g. how the build number was picked
  RELEASE_TAG                            git tag pushed for a store upload
  LOG_TAIL_FILE                          file with the last console lines; shown when the build did not succeed
  ATTACH_FILES                           newline- or ';'-separated paths to send
  SEND_FILES                             "false" to skip attachments
"""
from __future__ import annotations

import json
import mimetypes
import os
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

# Bot API upload limit is 50 MB; keep a margin for the multipart overhead.
TELEGRAM_MAX_UPLOAD_BYTES = 49 * 1024 * 1024
MESSAGE_LIMIT = 4000
LOG_TAIL_CHARS = 1500
HTTP_TIMEOUT_SECONDS = 300

STATUS_HEADLINE = {
    "success": "✅ Build succeeded",
    "unstable": "⚠️ Build finished with warnings",
    "failure": "❌ Build failed",
    "aborted": "⏹ Build stopped",
}


def env(name: str, default: str = "") -> str:
    return os.environ.get(name, default).strip()


def api_url(token: str, method: str) -> str:
    return f"https://api.telegram.org/bot{token}/{method}"


def post_json(token: str, method: str, payload: dict) -> None:
    request = urllib.request.Request(
        api_url(token, method),
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT_SECONDS) as response:
        body = json.loads(response.read().decode("utf-8"))
    if not body.get("ok"):
        raise RuntimeError(f"Telegram {method} failed: {body.get('description')}")


def send_document(token: str, chat_id: str, path: Path, caption: str) -> None:
    boundary = uuid.uuid4().hex
    mime = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
    head = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"chat_id\"\r\n\r\n{chat_id}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"caption\"\r\n\r\n{caption}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"document\"; filename=\"{path.name}\"\r\n"
        f"Content-Type: {mime}\r\n\r\n"
    ).encode("utf-8")
    tail = f"\r\n--{boundary}--\r\n".encode("utf-8")
    request = urllib.request.Request(
        api_url(token, "sendDocument"),
        data=head + path.read_bytes() + tail,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT_SECONDS) as response:
        body = json.loads(response.read().decode("utf-8"))
    if not body.get("ok"):
        raise RuntimeError(f"Telegram sendDocument failed: {body.get('description')}")


def build_message(status: str) -> str:
    app = env("APP_NAME", "App")
    lines = [f"{STATUS_HEADLINE.get(status, '❔ Build ' + status)} · {app}"]

    version = env("VERSION_NAME")
    code = env("BUILD_CODE")
    if version or code:
        lines.append(f"Version: {version or '?'}" + (f" ({code})" if code else ""))
    branch, commit = env("BRANCH"), env("GIT_COMMIT")[:7]
    if branch or commit:
        lines.append(f"Branch: {branch or '?'}" + (f" @ {commit}" if commit else ""))
    if env("BUILD_NUMBER"):
        lines.append(f"Jenkins: #{env('BUILD_NUMBER')}")
    if env("RELEASE_TAG"):
        lines.append(f"Tag: {env('RELEASE_TAG')}")

    for label, var in (
        ("Android", "ANDROID_RESULT"),
        ("iOS", "IOS_RESULT"),
        ("Google Play", "PLAY_RESULT"),
        ("App Store", "APPSTORE_RESULT"),
    ):
        if env(var):
            lines.append(f"{label}: {env(var)}")

    if status != "success":
        if env("FAILED_STAGE"):
            lines.append(f"Failed at: {env('FAILED_STAGE')}")
        if env("FAILURE_REASON"):
            lines.append(f"Reason: {env('FAILURE_REASON')}")

    notes = env("NOTES").replace("\\n", "\n")
    if notes:
        lines += [""] + [line for line in notes.splitlines() if line.strip()]

    changelog = env("CHANGELOG").replace("\\n", "\n")
    if changelog and status == "success":
        lines += ["", "What's new:", changelog]

    if env("BUILD_URL"):
        lines += ["", f"Log: {env('BUILD_URL')}console"]
    message = "\n".join(lines)

    tail = log_tail() if status != "success" else ""
    if tail:
        room = MESSAGE_LIMIT - len(message) - 30
        if room > 200:
            message += "\n\nLast log lines:\n" + tail[-room:]
    return message[:MESSAGE_LIMIT]


def log_tail() -> str:
    """Last console lines, without Jenkins' timestamp prefixes and blank lines."""
    path = Path(env("LOG_TAIL_FILE")) if env("LOG_TAIL_FILE") else None
    if not path or not path.is_file():
        return ""
    lines = []
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if line.startswith("[") and "] " in line[:40]:
            line = line.split("] ", 1)[1]
        if line and not line.startswith("[Pipeline]"):
            lines.append(line)
    return "\n".join(lines)[-LOG_TAIL_CHARS:]


def attachment_paths() -> list[Path]:
    raw = env("ATTACH_FILES").replace(";", "\n")
    return [Path(p.strip()) for p in raw.splitlines() if p.strip()]


def main() -> int:
    token = env("TELEGRAM_BOT_TOKEN")
    chat_id = env("TELEGRAM_CHAT_ID")
    if not token or not chat_id:
        print("TELEGRAM_BOT_TOKEN / TELEGRAM_CHAT_ID missing; skipping Telegram.", file=sys.stderr)
        return 1

    status = env("BUILD_STATUS", "failure").lower()
    post_json(token, "sendMessage", {"chat_id": chat_id, "text": build_message(status)})
    print(f"Telegram: {status} report sent.")

    if env("SEND_FILES", "true").lower() == "false":
        print("Telegram: attachments off (SEND_FILES=false).")
        return 0

    notes = []
    for path in attachment_paths():
        if not path.is_file():
            notes.append(f"Missing file, not sent: {path.name}")
            continue
        size = path.stat().st_size
        if size > TELEGRAM_MAX_UPLOAD_BYTES:
            notes.append(f"{path.name} is {size / 1048576:.0f} MB, over Telegram's 50 MB bot limit; it is saved in Jenkins.")
            continue
        try:
            send_document(token, chat_id, path, f"{env('APP_NAME', 'App')} {env('VERSION_NAME')} · {path.name}")
            print(f"Telegram: attached {path.name} ({size / 1048576:.1f} MB).")
        except (urllib.error.URLError, RuntimeError, OSError) as error:
            notes.append(f"Could not send {path.name}: {error}")

    if notes:
        post_json(token, "sendMessage", {"chat_id": chat_id, "text": "\n".join(notes)[:MESSAGE_LIMIT]})
        print("\n".join(notes), file=sys.stderr)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (urllib.error.URLError, RuntimeError, OSError) as error:
        print(f"Telegram notification failed: {error}", file=sys.stderr)
        sys.exit(1)
