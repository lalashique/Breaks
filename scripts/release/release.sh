#!/bin/zsh
# Build, zip and sign an update with its feed. Only --publish uploads anything.
# Usage: release.sh <version> <new-output-folder> [--publish]
set -euo pipefail
HERE=${0:A:h}; ROOT=${HERE:h:h}; source $HERE/config.sh
VERSION=${1:-}; [[ -n ${2:-} ]] || { echo "Usage: release.sh <x.y.z> <new-output-folder> [--publish]" >&2; exit 2; }
OUT=${2:A}; TAG=fork-v$VERSION   # not v*: that would start the original project's release workflow
[[ ! -e $OUT ]] || { echo "$OUT already exists" >&2; exit 1; }
[[ -n $FEED_URL ]] || { echo "Set REPO in config.sh first" >&2; exit 1; }
if [[ ${3:-} == --publish ]]; then
  [[ -n $REPO ]] || { echo "Set REPO in config.sh first" >&2; exit 1; }
  [[ -z $(git -C $ROOT status --porcelain) ]] || { echo "Commit your changes first" >&2; exit 1; }
fi

NOTES=$(awk -v v="## [$VERSION]" 'index($0,v)==1{on=1;next} on&&/^## \[/{exit} on' $ROOT/CHANGELOG.md)
[[ -n ${NOTES//[[:space:]]/} ]] || { echo "CHANGELOG.md has no text under '## [$VERSION]'" >&2; exit 1; }

mkdir -p $OUT/upload
$HERE/build.sh $VERSION $OUT
ZIP=$OUT/upload/Breaks-$VERSION.zip
ditto -c -k --sequesterRsrc --keepParent $OUT/Breaks.app $ZIP
print -r -- "$NOTES" > $OUT/upload/Breaks-$VERSION.md
TOOLS=${SPARKLE_DIR:-$ROOT/build/sparkle-$SPARKLE_VERSION}/bin
$TOOLS/generate_appcast --account $KEY_ACCOUNT --embed-release-notes \
  --download-url-prefix "${DOWNLOAD_PREFIX:-https://github.com/$REPO/releases/download/$TAG/}" $OUT/upload
grep -q 'sparkle:edSignature' $OUT/upload/appcast.xml || { echo "The feed has no signature" >&2; exit 1; }
echo "RELEASE_READY $OUT/upload"

if [[ ${3:-} == --publish ]]; then
  gh release create $TAG $ZIP $OUT/upload/appcast.xml --repo $REPO --target "$(git -C $ROOT rev-parse HEAD)" \
    --title "Breaks $VERSION" --notes-file $OUT/upload/Breaks-$VERSION.md --latest
fi
