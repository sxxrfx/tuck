#!/bin/zsh
# Builds build/Tuck.app. With --install, also copies it to /Applications and opens it.
set -e
cd "${0:A:h}/.."
swift build -c release --product Tuck
bin="$(swift build -c release --show-bin-path)/Tuck"
app=build/Tuck.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Tuck"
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
