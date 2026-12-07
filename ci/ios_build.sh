#!/bin/bash
# CI steps for CSI Hymns Book (iOS + embedded Watch app).
#
# Used by the Jenkinsfile, one subcommand per stage, and runnable by hand from any
# checkout of the repo:
#   bash ci/ios_build.sh info      read version/build, install Secrets.plist, resolve packages
#   bash ci/ios_build.sh test      run the swiftc logic checks in scripts/ and the XCTest unit tests (simulator)
#   bash ci/ios_build.sh archive   xcodebuild archive (Release, generic iOS device)
#   bash ci/ios_build.sh export    export a signed App Store IPA, verify it, copy it to build/ci/artifacts
#   bash ci/ios_build.sh set-build N   use build number N (picked by the Store Check stage) from here on
#   bash ci/ios_build.sh upload    export again with destination=upload (App Store Connect / TestFlight)
#   bash ci/ios_build.sh package   zip the dSYMs next to the IPA
#
# Inputs (environment):
#   BUILD_NUMBER_OVERRIDE   optional CFBundleVersion for this build (passed to xcodebuild as
#                           CURRENT_PROJECT_VERSION; the project file is never edited)
#   SECRETS_PLIST_SOURCE    agent-local Secrets.plist (default ~/.ci-secrets/csi-hymns-ios/Secrets.plist)
#   SPM_CACHE_DIR           where Swift packages are cloned (default ~/Library/Caches/ci-spm/csi-hymns-ios)
#   TEST_SIMULATOR          simulator for the unit tests (default: the first available iPhone)
set -euo pipefail

# Jenkins drives the agent over SSH with a minimal PATH.
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

cd "$(dirname "$0")/.."

readonly PROJECT="CSI Hymns App.xcodeproj"
readonly SCHEME="CSI Hymns App"
readonly APP_TARGET="CSI Hymns App"
readonly WATCH_TARGET="CSI Hymns Watch App"
readonly TEAM_ID="6854RXDB8K"
readonly ARTIFACT_PREFIX="CSI-Hymns-iOS"

readonly OUT_DIR="build/ci"
readonly ARCHIVE_PATH="$OUT_DIR/CSIHymns.xcarchive"
readonly DERIVED_DATA="$OUT_DIR/DerivedData"
readonly EXPORT_DIR="$OUT_DIR/export"
readonly UPLOAD_DIR="$OUT_DIR/upload"
readonly ARTIFACT_DIR="$OUT_DIR/artifacts"
readonly INFO_FILE="$OUT_DIR/build_info.env"
readonly EXPORT_RESULT_FILE="$OUT_DIR/export_result.env"
readonly CHANGELOG_FILE="$OUT_DIR/changelog.txt"

readonly SECRETS_SOURCE="${SECRETS_PLIST_SOURCE:-$HOME/.ci-secrets/csi-hymns-ios/Secrets.plist}"
readonly SECRETS_TARGET="CSI Hymns App/Secrets.plist"
readonly SPM_CACHE="${SPM_CACHE_DIR:-$HOME/Library/Caches/ci-spm/csi-hymns-ios}"
readonly EXPECTED_AUTHORITY_PREFIX="Apple Distribution"

BUILD_NUMBER_OVERRIDE="$(printf '%s' "${BUILD_NUMBER_OVERRIDE:-}" | tr -d '[:space:]')"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

# Values written by `info`; later subcommands read them back.
load_info() {
    [ -f "$INFO_FILE" ] || die "$INFO_FILE is missing; run 'bash ci/ios_build.sh info' first."
    # shellcheck disable=SC1090
    . "$INFO_FILE"
}

common_xcodebuild_args() {
    printf '%s\n' \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -configuration Release \
        -destination "generic/platform=iOS" \
        -derivedDataPath "$DERIVED_DATA" \
        -clonedSourcePackagesDirPath "$SPM_CACHE" \
        -onlyUsePackageVersionsFromResolvedFile
}

validate_build_number_override() {
    [ -z "$BUILD_NUMBER_OVERRIDE" ] && return 0
    # CFBundleVersion: one to three period-separated non-negative integers.
    if ! printf '%s' "$BUILD_NUMBER_OVERRIDE" | grep -Eq '^[0-9]+(\.[0-9]+){0,2}$'; then
        die "BUILD_NUMBER_OVERRIDE '$BUILD_NUMBER_OVERRIDE' is not a valid build number (use digits, e.g. 38)."
    fi
}

install_secrets() {
    [ -f "$SECRETS_SOURCE" ] || die "Agent-local Secrets.plist not found at $SECRETS_SOURCE. Copy the app's gitignored 'CSI Hymns App/Secrets.plist' there (chmod 600) so release builds can reach Supabase, PostHog and Jira."
    plutil -lint "$SECRETS_SOURCE" >/dev/null || die "$SECRETS_SOURCE is not a valid plist."
    install -m 600 "$SECRETS_SOURCE" "$SECRETS_TARGET"
    echo "Installed Secrets.plist from the agent-local copy."
}

# Prints KEY=value lines for the app and watch targets from xcodebuild -showBuildSettings.
read_build_settings() {
    local args=()
    while IFS= read -r line; do args+=("$line"); done < <(common_xcodebuild_args)
    local app_json="$OUT_DIR/build_settings_app.json"
    local watch_json="$OUT_DIR/build_settings_watch.json"
    xcodebuild -showBuildSettings -json "${args[@]}" 2>/dev/null > "$app_json"
    # The Watch app is an implicit dependency of the app scheme, so it has its own scheme query.
    xcodebuild -showBuildSettings -json -project "$PROJECT" -scheme "$WATCH_TARGET" -configuration Release \
        -destination "generic/platform=watchOS" -derivedDataPath "$DERIVED_DATA" \
        -clonedSourcePackagesDirPath "$SPM_CACHE" -onlyUsePackageVersionsFromResolvedFile 2>/dev/null > "$watch_json"
    python3 - "$app_json" "$watch_json" "$APP_TARGET" "$WATCH_TARGET" <<'PY'
import json, sys
app_path, watch_path, app_target, watch_target = sys.argv[1:5]
settings = {}
for path in (app_path, watch_path):
    with open(path, encoding="utf-8") as handle:
        settings.update({entry["target"]: entry["buildSettings"] for entry in json.load(handle)})
for prefix, target in (("APP", app_target), ("WATCH", watch_target)):
    if target not in settings:
        sys.exit(f"target {target} missing from build settings")
    values = settings[target]
    print(f"{prefix}_VERSION={values.get('MARKETING_VERSION', '')}")
    print(f"{prefix}_BUILD={values.get('CURRENT_PROJECT_VERSION', '')}")
    print(f"{prefix}_BUNDLE_ID={values.get('PRODUCT_BUNDLE_IDENTIFIER', '')}")
PY
}

write_changelog() {
    local version="$1"
    python3 - "$version" > "$CHANGELOG_FILE" <<'PY' || true
import json, sys
version = sys.argv[1]
with open("CSI Hymns App/changelog.json", encoding="utf-8") as handle:
    entries = json.load(handle)
for entry in entries:
    if entry.get("version") == version:
        print("\n".join(f"• {change}" for change in entry.get("changes", [])))
        break
PY
}

cmd_info() {
    validate_build_number_override
    mkdir -p "$OUT_DIR" "$SPM_CACHE"
    install_secrets

    local args=()
    while IFS= read -r line; do args+=("$line"); done < <(common_xcodebuild_args)
    echo "Resolving Swift packages from Package.resolved (cache: $SPM_CACHE)..."
    xcodebuild -resolvePackageDependencies "${args[@]}" -quiet

    local settings
    settings="$(read_build_settings)" || die "Could not read build settings for scheme '$SCHEME'."
    local APP_VERSION APP_BUILD APP_BUNDLE_ID WATCH_VERSION WATCH_BUILD WATCH_BUNDLE_ID
    eval "$settings"

    [ -n "$APP_VERSION" ] && [ -n "$APP_BUILD" ] || die "MARKETING_VERSION / CURRENT_PROJECT_VERSION are not set on target '$APP_TARGET'."
    if [ "$APP_VERSION" != "$WATCH_VERSION" ] || [ "$APP_BUILD" != "$WATCH_BUILD" ]; then
        die "Watch app version $WATCH_VERSION ($WATCH_BUILD) does not match the iOS app $APP_VERSION ($APP_BUILD); App Store Connect rejects mismatched watch apps."
    fi

    local build_code="${BUILD_NUMBER_OVERRIDE:-$APP_BUILD}"
    {
        echo "VERSION_NAME=$APP_VERSION"
        echo "BUILD_CODE=$build_code"
        echo "PROJECT_BUILD_CODE=$APP_BUILD"
        echo "BUNDLE_ID=$APP_BUNDLE_ID"
        echo "WATCH_BUNDLE_ID=$WATCH_BUNDLE_ID"
        echo "XCODE_VERSION=$(xcodebuild -version | head -1 | sed 's/^Xcode //')"
    } > "$INFO_FILE"
    write_changelog "$APP_VERSION"

    echo "------------------------------------------------------------"
    echo "App:        $APP_BUNDLE_ID (watch: $WATCH_BUNDLE_ID)"
    echo "Version:    $APP_VERSION"
    if [ -n "$BUILD_NUMBER_OVERRIDE" ]; then
        echo "Build:      $build_code (BUILD_NUMBER_OVERRIDE; project has $APP_BUILD)"
    else
        echo "Build:      $build_code (from the project)"
    fi
    echo "Commit:     $(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    echo "Xcode:      $(xcodebuild -version | tr '\n' ' ')"
    echo "Team:       $TEAM_ID"
    echo "------------------------------------------------------------"
}

# Name of the simulator the unit tests run on: TEST_SIMULATOR, else the first available iPhone.
pick_test_simulator() {
    if [ -n "${TEST_SIMULATOR:-}" ]; then
        printf '%s\n' "$TEST_SIMULATOR"
        return
    fi
    xcrun simctl list devices available \
        | sed -n -E 's/^[[:space:]]+(iPhone[^(]*[^ (])[[:space:]]+\([0-9A-F-]{36}\).*/\1/p' \
        | head -1
}

cmd_test() {
    # Pure logic compiled with swiftc and run (seconds).
    sh scripts/check-freeshow-formatter.sh
    sh scripts/check-lyrics-ticket-format.sh
    sh scripts/festive-logic-check/run.sh

    # XCTest unit tests (target "CSI Hymns AppTests") on a simulator; no signing needed.
    local simulator
    simulator="$(pick_test_simulator)"
    [ -n "$simulator" ] || die "No available iPhone simulator for the unit tests (set TEST_SIMULATOR)."
    echo "Unit tests on simulator: $simulator"
    xcodebuild test \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -destination "platform=iOS Simulator,name=$simulator" \
        -derivedDataPath "$OUT_DIR/test-derived-data" \
        -clonedSourcePackagesDirPath "$SPM_CACHE" \
        -onlyUsePackageVersionsFromResolvedFile \
        -only-testing:"CSI Hymns AppTests" \
        CODE_SIGNING_ALLOWED=NO \
        -quiet
}

cmd_archive() {
    load_info
    [ -f "$SECRETS_TARGET" ] || die "$SECRETS_TARGET is missing; run 'bash ci/ios_build.sh info' first."
    rm -rf "$ARCHIVE_PATH"

    local args=()
    while IFS= read -r line; do args+=("$line"); done < <(common_xcodebuild_args)
    # `info` recorded the effective build number; apply it when it differs from the project's.
    local overrides=()
    if [ "$BUILD_CODE" != "$PROJECT_BUILD_CODE" ]; then
        overrides+=("CURRENT_PROJECT_VERSION=$BUILD_CODE")
    fi

    echo "Archiving $VERSION_NAME ($BUILD_CODE)..."
    xcodebuild archive "${args[@]}" \
        -archivePath "$ARCHIVE_PATH" \
        -allowProvisioningUpdates \
        -quiet \
        ${overrides[@]+"${overrides[@]}"}
    [ -d "$ARCHIVE_PATH/Products/Applications/$APP_TARGET.app" ] || die "Archive finished without $APP_TARGET.app."
    echo "Archive: $ARCHIVE_PATH"
}

plist_value() {
    /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true
}

# Checks the exported IPA: watch app embedded, Secrets.plist bundled, versions, distribution signature.
verify_ipa() {
    local ipa="$1"
    UNZIP_DIR="$(mktemp -d)"
    trap 'rm -rf "$UNZIP_DIR"' EXIT
    local unzip_dir="$UNZIP_DIR"
    ditto -x -k "$ipa" "$unzip_dir"

    local app="$unzip_dir/Payload/$APP_TARGET.app"
    local watch="$app/Watch/$WATCH_TARGET.app"
    [ -d "$app" ] || die "IPA has no Payload/$APP_TARGET.app."
    [ -d "$watch" ] || die "IPA does not embed the Watch app at $APP_TARGET.app/Watch/$WATCH_TARGET.app."
    [ -f "$app/Secrets.plist" ] || die "Secrets.plist is not bundled in the app; release builds would have no Supabase config."

    local bundle version build watch_version watch_build
    bundle="$(plist_value "$app/Info.plist" CFBundleIdentifier)"
    version="$(plist_value "$app/Info.plist" CFBundleShortVersionString)"
    build="$(plist_value "$app/Info.plist" CFBundleVersion)"
    watch_version="$(plist_value "$watch/Info.plist" CFBundleShortVersionString)"
    watch_build="$(plist_value "$watch/Info.plist" CFBundleVersion)"
    [ "$bundle" = "$BUNDLE_ID" ] || die "IPA bundle id is '$bundle', expected '$BUNDLE_ID'."
    [ "$version" = "$VERSION_NAME" ] && [ "$build" = "$BUILD_CODE" ] \
        || die "IPA app is $version ($build), expected $VERSION_NAME ($BUILD_CODE)."
    [ "$watch_version" = "$VERSION_NAME" ] && [ "$watch_build" = "$BUILD_CODE" ] \
        || die "IPA watch app is $watch_version ($watch_build), expected $VERSION_NAME ($BUILD_CODE)."

    codesign --verify --deep --strict "$app" || die "codesign verification failed for the app."
    codesign --verify --deep --strict "$watch" || die "codesign verification failed for the watch app."

    local details authority team
    details="$(codesign -dvv "$app" 2>&1)"
    authority="$(printf '%s\n' "$details" | sed -n 's/^Authority=//p' | head -1)"
    team="$(printf '%s\n' "$details" | sed -n 's/^TeamIdentifier=//p' | head -1)"
    [ "$team" = "$TEAM_ID" ] || die "IPA is signed by team '$team', expected $TEAM_ID."
    case "$authority" in
        "$EXPECTED_AUTHORITY_PREFIX"*) ;;
        *) die "IPA is signed with '$authority', expected an $EXPECTED_AUTHORITY_PREFIX certificate." ;;
    esac

    echo "Verified: $bundle $version ($build), watch $watch_version ($watch_build), signed by $authority (team $team)."
    SIGNED_BY="$authority"
}

cmd_export() {
    load_info
    [ -d "$ARCHIVE_PATH" ] || die "$ARCHIVE_PATH is missing; run 'bash ci/ios_build.sh archive' first."
    rm -rf "$EXPORT_DIR" "$ARTIFACT_DIR" "$EXPORT_RESULT_FILE"

    xcodebuild -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$EXPORT_DIR" \
        -exportOptionsPlist ci/ExportOptions-export.plist \
        -allowProvisioningUpdates \
        -quiet

    local exported
    exported="$(find "$EXPORT_DIR" -maxdepth 1 -name '*.ipa' -type f | head -1)"
    [ -n "$exported" ] || die "xcodebuild -exportArchive produced no IPA in $EXPORT_DIR."

    SIGNED_BY=""
    verify_ipa "$exported"

    mkdir -p "$ARTIFACT_DIR"
    local ipa_path="$ARTIFACT_DIR/$ARTIFACT_PREFIX-$VERSION_NAME-$BUILD_CODE.ipa"
    cp "$exported" "$ipa_path"
    local ipa_bytes ipa_mb
    ipa_bytes="$(stat -f %z "$ipa_path")"
    ipa_mb="$(awk -v b="$ipa_bytes" 'BEGIN { printf "%.1f", b / 1048576 }')"
    {
        echo "IPA_PATH=$ipa_path"
        echo "IPA_BYTES=$ipa_bytes"
        echo "IPA_MB=$ipa_mb"
        echo "SIGNED_BY=$SIGNED_BY"
    } > "$EXPORT_RESULT_FILE"
    echo "IPA: $ipa_path ($ipa_mb MB)"
}

cmd_set_build() {
    load_info
    local code="${1:-}"
    printf '%s' "$code" | grep -Eq '^[0-9]+$' || die "set-build needs a whole number, got '$code'."
    sed -i '' -E "s/^BUILD_CODE=.*/BUILD_CODE=$code/" "$INFO_FILE"
    echo "Build number for this build: $code (project has $PROJECT_BUILD_CODE)"
}

cmd_upload() {
    load_info
    # App Store Connect API key when Jenkins has one (ASC_API_KEY), else the Apple ID signed into Xcode.
    # shellcheck disable=SC1091
    . ci/asc_key.sh
    [ -d "$ARCHIVE_PATH" ] || die "$ARCHIVE_PATH is missing; run 'bash ci/ios_build.sh archive' first."
    rm -rf "$UPLOAD_DIR"
    echo "Uploading $VERSION_NAME ($BUILD_CODE) to App Store Connect (TestFlight; not submitted for review)..."
    xcodebuild -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$UPLOAD_DIR" \
        -exportOptionsPlist ci/ExportOptions-upload.plist \
        -allowProvisioningUpdates \
        ${ASC_AUTH_ARGS[@]+"${ASC_AUTH_ARGS[@]}"}
}

cmd_package() {
    load_info
    local dsyms="$ARCHIVE_PATH/dSYMs"
    [ -d "$dsyms" ] || die "No dSYMs folder in $ARCHIVE_PATH."
    mkdir -p "$ARTIFACT_DIR"
    local zip_path="$ARTIFACT_DIR/$ARTIFACT_PREFIX-$VERSION_NAME-$BUILD_CODE-dSYMs.zip"
    rm -f "$zip_path"
    ditto -c -k --keepParent "$dsyms" "$zip_path"
    echo "dSYMs: $zip_path ($(find "$dsyms" -maxdepth 1 -name '*.dSYM' | wc -l | tr -d ' ') bundles)"
}

case "${1:-}" in
    info) cmd_info ;;
    test) cmd_test ;;
    archive) cmd_archive ;;
    export) cmd_export ;;
    set-build) cmd_set_build "${2:-}" ;;
    upload) cmd_upload ;;
    package) cmd_package ;;
    *) die "usage: bash ci/ios_build.sh info|test|archive|export|set-build N|upload|package" ;;
esac
