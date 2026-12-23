#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
Scripts/helpers.sh
app=".build/My Profiles.app"
flags=()
id=local.myprofiles.manager
if [[ "${1:-}" == fixture ]]; then
  app=".build/preview/My Profiles.app"
  id=local.myprofiles.fixture
  flags=(-D FIXTURE -D CHECKS Tests/Fixture.swift)
fi
mkdir -p "$app/Contents/"{MacOS,Resources,Helpers}
swiftc -parse-as-library Sources/Manager/*.swift "${flags[@]}" -o "$app/Contents/MacOS/MyProfiles"
# Remove retired components from incremental builds.
rm -rf "$app/Contents/Resources/Extension"
rm -f "$app/Contents/Helpers/Host"
cp .build/Helpers/Launcher "$app/Contents/Helpers/"
if [[ "$id" == local.myprofiles.fixture ]]; then
  swiftc -D FIXTURE Sources/Launcher/main.swift -o "$app/Contents/Helpers/Launcher"
fi
cp Resources/AppIcon.png "$app/Contents/Resources/"
cp -R Resources/Logos "$app/Contents/Resources/"
"$app/Contents/MacOS/MyProfiles" --build-icon
cp .build/App.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleExecutable</key><string>MyProfiles</string>
<key>CFBundleName</key><string>My Profiles</string>
<key>CFBundleIconFile</key><string>App.icns</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>0.4.1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>My Profiles Entry</string>
<key>CFBundleTypeExtensions</key><array><string>myprofile</string></array>
<key>CFBundleTypeRole</key><string>Viewer</string>
</dict></array>
</dict></plist>
PLIST
# Only legacy installations need a link back to local account annotations.
if [[ -f profiles/legacy.md ]]; then
  plutil -insert ProjectDirectory -string "$PWD" "$app/Contents/Info.plist"
fi
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
echo "$PWD/$app"
