# Jenkins pipeline: CSI Hymns Book (iOS)

The `Jenkinsfile` at the repo root archives the iOS app (with the embedded Watch app), exports a
signed App Store IPA, optionally uploads it to App Store Connect / TestFlight, and posts the result
to Telegram. It runs on the agent `MacBook Pro M1 Pro — Builder` (driven over SSH from the Mac Mini
controller). Every stage calls `ci/ios_build.sh <step>`, so any stage can be run by hand from a checkout.

## Parameters

| Name | Default | Meaning |
|------|---------|---------|
| `BRANCH` | `dev` | Branch to build (`dev` or `main`). The job SCM branch is `*/${BRANCH}`. |
| `BUILD_NUMBER_OVERRIDE` | empty | CFBundleVersion for this build only (e.g. `38`). Passed to `xcodebuild` as `CURRENT_PROJECT_VERSION=<n>` for both the app and the Watch app. No file is edited. Empty = the project's `CURRENT_PROJECT_VERSION`. |
| `RUN_TESTS` | `true` | Run the swiftc logic checks in `scripts/` (a few seconds, no simulator). |
| `DEPLOY_APP_STORE` | `false` | Upload to App Store Connect / TestFlight. Never submits for review. |
| `SEND_TO_TELEGRAM` | `true` | Attach the IPA to the Telegram report (skipped with a note if over 50 MB). |

## Version and build numbers

- Version (`CFBundleShortVersionString`) = `MARKETING_VERSION`, build (`CFBundleVersion`) =
  `CURRENT_PROJECT_VERSION`, both set in `CSI Hymns App.xcodeproj/project.pbxproj` for the app and
  Watch targets (`GENERATE_INFOPLIST_FILE = YES`; no agvtool). Bump them in Xcode as usual.
- `info` reads both with `xcodebuild -showBuildSettings` and fails if the Watch app's version or build
  differs from the iOS app's (App Store Connect rejects that).
- App Store Connect needs a new build number for every upload of the same version: bump the project or
  set `BUILD_NUMBER_OVERRIDE`.

## Credentials and agent-local files

| What | Where | Used by |
|------|-------|---------|
| `macbook-keychain-password` | Jenkins secret text: the MacBook login password | Keychain Unlock. Without it the stage fails with "Add Jenkins secret text credential macbook-keychain-password (MacBook login password) to enable iOS signing." |
| `telegram-bot-token`, `telegram-chat-id` | Jenkins secret text | Telegram report |
| `Secrets.plist` | `/Users/reyzie29/.ci-secrets/csi-hymns-ios/Secrets.plist` (dir 700, file 600) | Copied into `CSI Hymns App/Secrets.plist` (gitignored) before the build; deleted in `post { cleanup }`. Release builds read Supabase, PostHog and Jira settings only from this bundled file. Refresh the copy whenever the local file changes. |
| Apple ID | Signed into Xcode on the MacBook (Xcode > Settings > Accounts), team 6854RXDB8K | Automatic signing with `-allowProvisioningUpdates` (cloud-managed Apple Distribution certificate) and the App Store upload |

Swift packages are cloned to `~/Library/Caches/ci-spm/csi-hymns-ios` (outside the workspace) so
firebase-ios-sdk is not re-cloned on every build; versions come only from the committed `Package.resolved`.

## Stages

1. **Checkout & Info**: `checkout scm`, validate `BUILD_NUMBER_OVERRIDE`, install `Secrets.plist`, resolve
   Swift packages, print version, build, bundle IDs, commit and Xcode version.
2. **Keychain Unlock**: unlocks the login keychain with `macbook-keychain-password` (codesign fails with
   errSecInternalComponent over SSH otherwise).
3. **Test** (`RUN_TESTS`): `scripts/check-freeshow-formatter.sh`, `scripts/check-lyrics-ticket-format.sh`,
   `scripts/festive-logic-check/run.sh`. The project has no XCTest target.
4. **Archive**: `xcodebuild archive`, scheme `CSI Hymns App`, Release, `generic/platform=iOS`, automatic signing.
5. **Export**: `xcodebuild -exportArchive` with `ci/ExportOptions-export.plist` (app-store-connect, destination
   export), then verifies the IPA: Watch app embedded, `Secrets.plist` bundled, version and build of both apps,
   `codesign --verify --deep --strict`, Apple Distribution certificate of team 6854RXDB8K. The IPA is copied to
   `build/ci/artifacts/CSI-Hymns-iOS-<version>-<build>.ipa`.
6. **Deploy App Store** (`DEPLOY_APP_STORE`): `xcodebuild -exportArchive` with `ci/ExportOptions-upload.plist`
   (destination upload). The build appears in App Store Connect / TestFlight after processing.
7. **Archive Artifacts**: zips the archive's dSYMs and archives the IPA and dSYMs zip in Jenkins.

`post` sends the Telegram report (success, unstable, failure or aborted, with the failed stage), then
`cleanup` deletes `Secrets.plist` and wipes the workspace.

## Running by hand

From a clean checkout on the MacBook, in a GUI session (or after unlocking the login keychain):

```sh
bash ci/ios_build.sh info        # BUILD_NUMBER_OVERRIDE=38 bash ci/ios_build.sh info to override
bash ci/ios_build.sh test
bash ci/ios_build.sh archive
bash ci/ios_build.sh export      # IPA in build/ci/artifacts
bash ci/ios_build.sh package     # dSYMs zip in build/ci/artifacts
bash ci/ios_build.sh upload      # uploads to App Store Connect: only when you mean it
```

`BUILD_NUMBER_OVERRIDE` is read only by `info`; later steps use the build number it recorded in
`build/ci/build_info.env`.

## Store Check, build numbers, release notes and tags

- **Store Check** (runs before any build minute is spent): `ci/store_preflight.sh` runs `ci/store_check.rb`, which
  reads, read-only, every build number Google Play (all uploaded bundles/APKs) and App Store Connect (needs the
  Jenkins file credential `app-store-connect-api-key`) already have. `ci/pick_build_number.py` then picks:
  `BUILD_NUMBER_OVERRIDE` if set; else with `AUTO_BUILD_NUMBER` (default on) the highest of the number in the code
  and each store's highest + 1; else the number in the code. A requested upload that the store would refuse
  (number already used, or an App Store version not above the live one) stops the build here.
  Only the Jenkins workspace uses the picked number; the repo is never edited.
- **Release notes**: `ci/release_notes.py` writes "What's new" (the app's changelog when there is one, else the
  commit subjects since the last release tag, without ci/chore/docs commits) for Google Play and the Telegram report.
- **Tags**: after a store upload `ci/tag_release.sh` tags the commit (`<app>-<android|ios>-v<version>-<build>`) and
  pushes the tag. A failed push is only noted in the report.
- **App Store Connect API key** (`app-store-connect-api-key`, fastlane JSON with `key_id`, `issuer_id`, `key`):
  when present, uploads sign in with it (`ci/asc_key.sh`) instead of the Apple ID in Xcode.
- **Failure reports** include the last console lines once the script approvals for `RunWrapper.getRawBuild` and
  `Run.getLog(int)` are approved in Manage Jenkins > In-process Script Approval.
