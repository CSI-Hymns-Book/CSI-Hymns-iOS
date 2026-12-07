# shellcheck shell=bash
# Source this, then use "${ASC_AUTH_ARGS[@]}" with xcodebuild -exportArchive / altool.
# With ASC_API_KEY (Jenkins file credential app-store-connect-api-key, fastlane JSON: key_id, issuer_id, key)
# uploads sign in with the App Store Connect API key. Without it the array is empty and xcodebuild uses the
# Apple ID signed into Xcode on this MacBook, as before.
ASC_AUTH_ARGS=()
if [ -n "${ASC_API_KEY:-}" ] && [ -f "$ASC_API_KEY" ]; then
    ASC_P8="${WORKSPACE:-$(pwd)}/build/ci/asc_key.p8"
    mkdir -p "$(dirname "$ASC_P8")"
    # strict=False: the key pasted into Jenkins may keep real line breaks inside the "key" string.
    ASC_FIELDS="$(umask 077 && python3 - "$ASC_API_KEY" "$ASC_P8" <<'PY'
import json, sys
with open(sys.argv[1]) as handle:
    data = json.loads(handle.read(), strict=False)
missing = [name for name in ("key", "key_id", "issuer_id") if not str(data.get(name, "")).strip()]
if missing:
    sys.exit("App Store Connect key credential is missing: " + ", ".join(missing))
with open(sys.argv[2], "w") as out:
    out.write(data["key"].strip() + "\n")
print(data["key_id"].strip(), data["issuer_id"].strip())
PY
)" || { echo "App Store Connect: could not read the API key credential" >&2; exit 1; }
    read -r ASC_KEY_ID ASC_ISSUER_ID <<< "$ASC_FIELDS"
    ASC_AUTH_ARGS=(-authenticationKeyPath "$ASC_P8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
    echo "App Store Connect: signing in with API key $ASC_KEY_ID"
else
    echo "App Store Connect: no API key credential; using the Apple ID signed into Xcode"
fi
