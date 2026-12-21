#!/usr/bin/env bash
# Store Check stage, shared by every app pipeline: read the build numbers Google Play and App Store Connect
# already have (ci/store_check.rb, read-only) and pick this build's number (ci/pick_build_number.py).
#
# Env in:  STORE_ANDROID_PACKAGE and/or STORE_IOS_BUNDLE_ID, VERSION_NAME, REPO_CODE, BUILD_NUMBER_OVERRIDE,
#          AUTO_BUILD_NUMBER, DEPLOY_PLAY, DEPLOY_APP_STORE, BUNDLE_GEMFILE (a Gemfile with fastlane),
#          optional PLAY_JSON_KEY / ASC_API_KEY (Jenkins file credentials)
# Out:     build/ci/store.env (what the stores have), build/ci/build_number.env (BUILD_CODE, BUILD_NOTE)
# Exit 2:  the requested upload would be refused; nothing should be built.
set -uo pipefail

CI_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="build/ci"
mkdir -p "$OUT_DIR"
export PATH="/opt/homebrew/opt/ruby/bin:/opt/homebrew/lib/ruby/gems/4.0.0/bin:/opt/homebrew/bin:$PATH"
export BUNDLE_PATH="${BUNDLE_PATH:-$HOME/.ci-cache/bundle}"

# fastlane needs strict JSON, but the key may have been pasted with real line breaks inside the "key"
# string: give it a clean private copy, removed when this script ends.
if [ -n "${ASC_API_KEY:-}" ] && [ -f "$ASC_API_KEY" ]; then
    clean_key="$(mktemp)"
    trap 'rm -f "$clean_key"' EXIT
    if python3 -c 'import json,sys; json.dump(json.load(open(sys.argv[1]), strict=False), open(sys.argv[2], "w"))' \
        "$ASC_API_KEY" "$clean_key" 2>/dev/null; then
        export ASC_API_KEY="$clean_key"
    fi
fi

args=(--out "$OUT_DIR/store.env" --version "${VERSION_NAME:-}")
[ -n "${STORE_ANDROID_PACKAGE:-}" ] && args+=(--android "$STORE_ANDROID_PACKAGE")
[ -n "${STORE_IOS_BUNDLE_ID:-}" ] && args+=(--ios "$STORE_IOS_BUNDLE_ID")

if ! { bundle check >/dev/null 2>&1 || bundle install --jobs 4 >/dev/null; } ||
   ! bundle exec ruby "$CI_DIR/store_check.rb" "${args[@]}"; then
    echo "Store check could not run; using the build number from the code." >&2
    printf 'PLAY_CHECKED=false\nPLAY_NOTE=store check did not run\nASC_CHECKED=false\nASC_NOTE=store check did not run\n' \
        > "$OUT_DIR/store.env"
fi

STORE_FILE="$OUT_DIR/store.env" OUT_FILE="$OUT_DIR/build_number.env" python3 "$CI_DIR/pick_build_number.py"
