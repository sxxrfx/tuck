#!/bin/zsh
# Builds build/Tuck 2.app. The program inside it is also the command line.
#   ARCHS="arm64 x86_64" scripts/build.sh    for a release that also runs on Macs with an Intel processor
set -euo pipefail
cd "${0:A:h:h}"
app="build/Tuck 2.app" made=build/made slices=()
rm -rf $app
mkdir -p $made $app/Contents/MacOS $app/Contents/Resources
for arch in ${=ARCHS:-arm64}; do
  swiftc -Osize -swift-version 5 -target $arch-apple-macos26.0 -whole-module-optimization -module-name Tuck -module-cache-path $made/cache \
         -Xlinker -dead_strip -Xlinker -objc_stubs_small -Xlinker -no_exported_symbols Sources/Core/*.swift Sources/App/*.swift -o $made/tuck-$arch
  slices+=$made/tuck-$arch
done
lipo -create $slices -output $app/Contents/MacOS/tuck
strip -rSTx $app/Contents/MacOS/tuck 2>/dev/null
cp scripts/Info.plist $app/Contents/
cp assets/Tuck.icns $app/Contents/Resources/ 2>/dev/null || true
codesign --force --sign - $app 2>/dev/null
stat -f '%z bytes %N' $app/Contents/MacOS/tuck $app/Contents/Resources/*(N)
