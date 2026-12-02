#!/bin/zsh
# Builds Bento.app and installs it to /Applications.
# If Bento is running, the install is deferred until you quit it (sessions are not killed).
set -e
cd "$(dirname "$0")"
ROOT=$PWD
(cd app && swift build -c release)
APP="$ROOT/build/Bento.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp app/.build/release/Dashi "$APP/Contents/MacOS/Dashi"
# app icon = icons/bento.png (see tools/bento2.swift)
if [ ! -f build/AppIcon.icns ] || [ icons/bento.png -nt build/AppIcon.icns ]; then
  S=build/AppIcon-bento.iconset; rm -rf $S; mkdir -p $S
  for s in 16 32 128 256 512; do sips -z $s $s icons/bento.png --out $S/icon_${s}x${s}.png >/dev/null; d=$((s*2)); sips -z $d $d icons/bento.png --out $S/icon_${s}x${s}@2x.png >/dev/null; done
  iconutil -c icns $S -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# macOS 26+ puts non-squircle icons on a grey plate: apply the png as a custom icon
{ [ ! -f build/seticon ] || [ tools/seticon.swift -nt build/seticon ]; } && swiftc -O tools/seticon.swift -o build/seticon
cp icons/bento.png "$HOME/Library/Caches/dashi-icon.png"
mkdir -p "$APP/Contents/Resources/Fonts" && cp fonts/*.otf fonts/*.ttf "$APP/Contents/Resources/Fonts/"
mkdir -p "$APP/Contents/Resources/Sounds" && cp sounds/*.wav "$APP/Contents/Resources/Sounds/"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Bento</string>
  <key>CFBundleDisplayName</key><string>Bento</string>
  <key>CFBundleIdentifier</key><string>dev.kevyn.dashi</string>
  <key>CFBundleExecutable</key><string>Dashi</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>ATSApplicationFontsPath</key><string>Fonts</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
</dict></plist>
PL
xattr -cr "$APP"
# Code signing: if a local self-signed code-signing certificate named $BENTO_SIGN_ID
# (default "Kevyn Dev") exists in your keychain, use it so macOS permissions such as
# Full Disk Access survive rebuilds. Otherwise fall back to ad-hoc signing.
SIGN_ID="${BENTO_SIGN_ID:-Kevyn Dev}"
if security find-identity -p codesigning | grep -q "$SIGN_ID"; then
  codesign --force --deep -s "$SIGN_ID" "$APP"
else
  codesign --force --deep -s - "$APP"
fi
if ps -axo comm | grep -q "MacOS/Dashi$"; then
  echo "Bento is running: it will be installed when you quit it."
  rm -rf "$HOME/Library/Caches/dashi-update"; mkdir -p "$HOME/Library/Caches/dashi-update"
  cp -R "$APP" "$HOME/Library/Caches/dashi-update/Bento.app"
  cp build/seticon "$HOME/Library/Caches/dashi-update/seticon"
  cat > "$HOME/Library/Caches/dashi-update/install.sh" <<'SH'
#!/bin/zsh
while ps -axo comm | grep -q "MacOS/Dashi$"; do sleep 2; done
rm -rf /Applications/Bento.app
cp -R "$HOME/Library/Caches/dashi-update/Bento.app" /Applications/Bento.app
"$HOME/Library/Caches/dashi-update/seticon" "$HOME/Library/Caches/dashi-icon.png" /Applications/Bento.app
open /Applications/Bento.app
launchctl remove dev.kevyn.dashi-update
SH
  launchctl remove dev.kevyn.dashi-update 2>/dev/null || true
  launchctl submit -l dev.kevyn.dashi-update -- /bin/zsh "$HOME/Library/Caches/dashi-update/install.sh"
else
  rm -rf /Applications/Bento.app
  cp -R "$APP" /Applications/Bento.app
  build/seticon icons/bento.png /Applications/Bento.app >/dev/null
  echo "ok: /Applications/Bento.app"
fi
