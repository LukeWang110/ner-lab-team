#!/bin/zsh
set -eu
cd "${0:A:h}"
tempdir="$(mktemp -d)"
app="$tempdir/NER-Lab-Team.app/Contents"
mkdir -p "$app/MacOS" .build/swiftcache
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>NER Lab Team</string>
<key>CFBundleDisplayName</key><string>NER Lab Team</string>
<key>CFBundleExecutable</key><string>NERLab</string>
<key>CFBundleIdentifier</key><string>local.nerlab.team</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string></array>
<key>CFBundleShortVersionString</key><string>1.2</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -target arm64-apple-macosx14.0 -parse-as-library -swift-version 5 -module-cache-path "$PWD/.build/swiftcache" Engine.swift Lab.swift -o "$app/MacOS/NERLab"
codesign -s - --force "$tempdir/NER-Lab-Team.app"
codesign --verify --strict "$tempdir/NER-Lab-Team.app"
ditto --norsrc "$tempdir/NER-Lab-Team.app" NER-Lab-Team.app
codesign --verify NER-Lab-Team.app
