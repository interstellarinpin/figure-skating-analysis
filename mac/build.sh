#!/bin/zsh
# Build "Jump Compare.app" (native macOS) into dist/.
# Needs only the Xcode Command Line Tools (swiftc, sips, iconutil, codesign).
#   mac/build.sh            build dist/Jump Compare.app
#   mac/build.sh --install  also copy it to ~/Applications (shows in Launchpad/Spotlight)
set -euo pipefail

ROOT="${0:A:h:h}"
APP="$ROOT/dist/Jump Compare.app"
C="$APP/Contents"

rm -rf "$APP"
mkdir -p "$C/MacOS" "$C/Resources/web/media"

echo "• compiling"
# Some Command Line Tools releases ship two modulemaps that both define
# 'SwiftBridging' (error: redefinition of module). Rather than editing system files,
# hand the compiler a virtual-filesystem overlay that swaps one for an empty file.
TMP="$(mktemp -d)"
EXTRA=()
DUP=/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
if [[ -f "$DUP" && -f "${DUP:h}/bridging.modulemap" ]] && grep -q "module SwiftBridging" "$DUP"; then
  : > "$TMP/empty.modulemap"
  cat > "$TMP/overlay.yaml" <<EOF
{ "version": 0, "case-sensitive": "false", "roots": [
  { "type": "directory", "name": "${DUP:h}", "contents": [
    { "type": "file", "name": "module.modulemap", "external-contents": "$TMP/empty.modulemap" } ] } ] }
EOF
  EXTRA=(-vfsoverlay "$TMP/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$TMP/overlay.yaml")
fi
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" "${EXTRA[@]}" \
  "$ROOT/mac/main.swift" -o "$C/MacOS/JumpCompare" \
  -framework Cocoa -framework WebKit

echo "• bundling page and sample clips"
cp "$ROOT/mac/Info.plist" "$C/Info.plist"
cp "$ROOT/web/compare.html" "$C/Resources/web/"
cp "$ROOT"/web/media/*.mp4 "$C/Resources/web/media/"

echo "• icon"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$ROOT/mac/AppIcon-1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$ROOT/mac/AppIcon-1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$C/Resources/AppIcon.icns"

echo "• signing (ad-hoc, for this Mac)"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

echo "✓ built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Jump Compare.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "✓ installed: ~/Applications/Jump Compare.app"
fi
