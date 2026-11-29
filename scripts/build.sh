#!/bin/zsh
# Builds build/Tuck.app.
#   --install  also copies it to /Applications and opens it
#   --zip      builds for Apple silicon and Intel and makes build/Tuck.zip for a release
set -e
cd "${0:A:h}/.."
arch=()
[[ $1 == --zip ]] && arch=(--arch arm64 --arch x86_64)
swift build -c release --product Tuck $arch
bin="$(swift build -c release $arch --show-bin-path)/Tuck"
app=build/Tuck.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Tuck"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp assets/Tuck.icns "$app/Contents/Resources/Tuck.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.sxxrfx.tuck</string>
    <key>CFBundleName</key><string>Tuck</string>
    <key>CFBundleExecutable</key><string>Tuck</string>
    <key>CFBundleIconFile</key><string>Tuck</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
if [[ $1 == --install ]]; then
    pkill -x Tuck || true
    rm -rf /Applications/Tuck.app
    cp -R "$app" /Applications/Tuck.app
    open /Applications/Tuck.app
fi
if [[ $1 == --zip ]]; then
    rm -f build/Tuck.zip
    ditto -c -k --norsrc --noextattr --keepParent "$app" build/Tuck.zip
fi
