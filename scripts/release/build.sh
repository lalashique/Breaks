#!/bin/zsh
# Build a signed Breaks.app without Xcode. Usage: build.sh <version> <output-folder>
# Optional: SPARKLE_DIR (unpacked Sparkle), SOURCES (other source folder), EXTRA_PLIST (merged into Info.plist).
set -euo pipefail
HERE=${0:A:h}; ROOT=${HERE:h:h}; source $HERE/config.sh
[[ ${1:-} =~ '^[0-9]+\.[0-9]+\.[0-9]+$' && -n ${2:-} ]] || { echo "Usage: build.sh <x.y.z> <output-folder>" >&2; exit 2; }
VERSION=$1; OUT=${2:A}; SRC=${SOURCES:-$ROOT/Breaks}; APP=$OUT/Breaks.app
[[ ! -e $APP ]] || { echo "$APP already exists" >&2; exit 1; }
WORK=$(mktemp -d)

if [[ -z ${SPARKLE_DIR:-} ]]; then
  SPARKLE_DIR=$ROOT/build/sparkle-$SPARKLE_VERSION
  if [[ ! -d $SPARKLE_DIR ]]; then
    curl -fsSL -o $WORK/sparkle.tar.xz https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz
    echo "$SPARKLE_SHA256  $WORK/sparkle.tar.xz" | shasum -a 256 -c - >&2
    mkdir -p $WORK/sparkle $ROOT/build; tar -xJf $WORK/sparkle.tar.xz -C $WORK/sparkle
    mv $WORK/sparkle $SPARKLE_DIR
  fi
fi

C=$APP/Contents; mkdir -p $C/MacOS $C/Resources $C/Frameworks
cp $HERE/Info.plist $C/Info.plist
set_key() { plutil -replace $1 -string "$2" $C/Info.plist; }
set_key CFBundleIdentifier $BUNDLE_ID
set_key CFBundleShortVersionString $VERSION
set_key CFBundleVersion $VERSION
set_key SUPublicEDKey $PUBLIC_ED_KEY
set_key SUFeedURL "$FEED_URL"
[[ -z ${EXTRA_PLIST:-} ]] || /usr/libexec/PlistBuddy -c "Merge \"$EXTRA_PLIST\"" $C/Info.plist

ICONS=$ROOT/Breaks/Assets.xcassets/AppIcon.appiconset; SET=$WORK/AppIcon.iconset; mkdir $SET
for s in 16 32 128 256 512; do
  cp $ICONS/icon-$s.png $SET/icon_${s}x${s}.png; cp $ICONS/icon-$s@2x.png $SET/icon_${s}x${s}@2x.png
done
iconutil -c icns $SET -o $C/Resources/AppIcon.icns
cp $ROOT/Breaks/PrivacyInfo.xcprivacy $C/Resources/
cp $SPARKLE_DIR/LICENSE $C/Resources/Sparkle-LICENSE.txt

# The Downloader service is only for apps without network access; ours has it.
rsync -a --exclude Downloader.xpc $SPARKLE_DIR/Sparkle.framework $C/Frameworks/

swiftc -O -whole-module-optimization -swift-version 5 -parse-as-library \
  -target arm64-apple-macosx13.0 -sdk "$(xcrun --show-sdk-path)" -default-isolation MainActor \
  -enable-upcoming-feature NonisolatedNonsendingByDefault -enable-upcoming-feature InferIsolatedConformances \
  -enable-upcoming-feature DisableOutwardActorInference -enable-upcoming-feature GlobalActorIsolatedTypesUsability \
  -enable-upcoming-feature InferSendableFromCaptures -enable-upcoming-feature MemberImportVisibility \
  -F $SPARKLE_DIR -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  -file-prefix-map $SRC=Breaks -file-prefix-map $WORK=work -module-name Breaks -o $C/MacOS/Breaks $SRC/**/*.swift

strip -S $C/MacOS/Breaks   # debug info holds local paths
if grep -qa "$HOME" $C/MacOS/Breaks; then echo "The app contains local paths" >&2; exit 1; fi

# Entitlements only this build needs; App Store builds use Breaks.entitlements as is.
ENT=$WORK/app.entitlements; cp $ROOT/Breaks/Breaks.entitlements $ENT
cat > $WORK/extra.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>com.apple.security.network.client</key><true/>
<key>com.apple.security.temporary-exception.mach-lookup.global-name</key>
<array><string>$BUNDLE_ID-spks</string><string>$BUNDLE_ID-spki</string></array>
</dict></plist>
P
/usr/libexec/PlistBuddy -c "Merge \"$WORK/extra.plist\"" $ENT

F=$C/Frameworks/Sparkle.framework
sign() { codesign --force --sign "$SIGN_IDENTITY" "$@"; }
sign -o runtime $F/Versions/B/XPCServices/Installer.xpc
sign -o runtime $F/Versions/B/Autoupdate
sign -o runtime $F/Versions/B/Updater.app
sign -o runtime $F
sign --entitlements $ENT $APP
codesign --verify --deep --strict $APP
[[ -n $FEED_URL ]] || echo "NOTE: no REPO or FEED_URL set, so this build can't update itself." >&2
echo "BUILD_OK $APP ($VERSION)"
