#!/usr/bin/env bash
# Tag the built commit after a store upload and push the tag, so the repo shows what each store has.
# Usage: bash ci/tag_release.sh <tag> <message>. Prints the tag on success; exit 1 = not tagged (non-fatal
# for the build: the Jenkinsfile only notes it).
set -uo pipefail
tag="$1"
message="$2"
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    echo "$tag"
    exit 0
fi
git -c user.name="Jenkins" -c user.email="jenkins@reyziehomelab.com" tag -a "$tag" -m "$message" || exit 1
if ! git push origin "refs/tags/$tag" 2>&1; then
    echo "Could not push $tag (tag kept only in this workspace)" >&2
    exit 1
fi
echo "$tag"
