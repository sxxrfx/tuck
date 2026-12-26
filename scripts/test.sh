#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p build/made
swiftc -j6 -Onone -swift-version 5 -module-cache-path build/made/cache Sources/Core/*.swift Tests/main.swift -o build/made/tests
exec build/made/tests
