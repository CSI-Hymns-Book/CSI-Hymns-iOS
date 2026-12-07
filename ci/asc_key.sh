# shellcheck shell=bash
# Source this, then use "${ASC_AUTH_ARGS[@]}" with xcodebuild -exportArchive / altool.
# With ASC_API_KEY (Jenkins file credential app-store-connect-api-key, fastlane JSON: key_id, issuer_id, key)
# uploads sign in with the App Store Connect API key. Without it the array is empty and xcodebuild uses the
# Apple ID signed into Xcode on this MacBook, as before.
ASC_AUTH_ARGS=()
if [ -n "${ASC_API_KEY:-}" ] && [ -f "$ASC_API_KEY" ]; then
    ASC_P8="${WORKSPACE:-$(pwd)}/build/ci/asc_key.p8"
    mkdir -p "$(dirname "$ASC_P8")"
    ( umask 077 && python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["key"])' "$ASC_API_KEY" > "$ASC_P8" )
    ASC_KEY_ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["key_id"])' "$ASC_API_KEY")"
    ASC_ISSUER_ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issuer_id"])' "$ASC_API_KEY")"
    ASC_AUTH_ARGS=(-authenticationKeyPath "$ASC_P8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
    echo "App Store Connect: signing in with API key $ASC_KEY_ID"
else
    echo "App Store Connect: no API key credential; using the Apple ID signed into Xcode"
fi
