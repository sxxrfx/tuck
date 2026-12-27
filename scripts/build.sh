#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
app="build/Tuck 2.app" made=build/made slices=()
# With --is-built it only says whether the app that is there was made from the files as they are now.
from=$(print ${ARCHS:-arm64}; shasum Sources/*/*.swift scripts/build.sh scripts/Info.plist assets/*.icns(N))
[[ ${1:-} == --is-built ]] && { [[ -d $app && $from == "$(cat $made/built 2>/dev/null)" ]]; exit }
rm -rf $app $made/built
mkdir -p $made $app/Contents/MacOS $app/Contents/Resources
for arch in ${=ARCHS:-arm64}; do
  swiftc -j6 -Osize -swift-version 5 -target $arch-apple-macos26.0 -whole-module-optimization -module-name Tuck -module-cache-path ${CACHE:-$made/cache} \
         -Xlinker -dead_strip -Xlinker -objc_stubs_small -Xlinker -no_exported_symbols Sources/Core/*.swift Sources/App/*.swift -o $made/tuck-$arch
  slices+=$made/tuck-$arch
done
lipo -create $slices -output $app/Contents/MacOS/tuck
strip -rSTx $app/Contents/MacOS/tuck 2>/dev/null
cp scripts/Info.plist $app/Contents/
cp assets/Tuck.icns $app/Contents/Resources/ 2>/dev/null || true
codesign --force --sign - $app 2>/dev/null
stat -f '%z bytes %N' $app/Contents/MacOS/tuck $app/Contents/Resources/*(N)
print -r -- $from > $made/built
