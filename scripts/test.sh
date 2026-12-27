#!/bin/zsh
# The core's tests: one program, on a made-up disk and a made-up Mac.
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p build/made
swiftc -j6 -Onone -swift-version 5 -module-cache-path build/made/cache Sources/Core/*.swift Sources/App/MacDisk.swift Tests/Core/*.swift -o build/made/tests
exec build/made/tests
