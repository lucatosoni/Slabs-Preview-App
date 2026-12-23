#!/bin/zsh
# Builds a universal (Apple silicon + Intel) Release of Slabs Preview and packages it
# for a GitHub release: dist/Slabs-Preview-<version>-macOS.zip and .dmg, plus SHA-256 sums.
set -euo pipefail

cd "${0:A:h}/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

APP_NAME="Slabs Preview"
DERIVED="build/DerivedData-dist"
DIST="dist"

xcodegen generate --quiet

xcodebuild -project Lastre.xcodeproj -scheme Lastre -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$DERIVED" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  build -quiet

APP="$DERIVED/Build/Products/Release/$APP_NAME.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
BASE="Slabs-Preview-$VERSION-macOS"

echo "Architetture: $(lipo -archs "$APP/Contents/MacOS/$APP_NAME")"
codesign --verify --deep --strict "$APP"

mkdir -p "$DIST"
rm -f "$DIST"/*.zip "$DIST"/*.dmg "$DIST/SHA256SUMS.txt"

# ZIP (ditto keeps bundle metadata, symlinks and the code signature intact).
ditto -c -k --sequesterRsrc --keepParent "$APP" "$DIST/$BASE.zip"

# DMG with a shortcut to /Applications for drag-and-drop install.
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "$APP_NAME $VERSION" -srcfolder "$STAGE" \
  -fs HFS+ -format UDZO -ov "$DIST/$BASE.dmg"

(cd "$DIST" && shasum -a 256 "$BASE.zip" "$BASE.dmg" > SHA256SUMS.txt)

echo "Pacchetti pronti in $DIST/:"
ls -lh "$DIST"
