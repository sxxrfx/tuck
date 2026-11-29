#!/bin/zsh
# Runs the tests. Without Xcode, Swift has to be told where the testing macros are.
set -e
cd "${0:A:h}/.."
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
flags=()
[[ -d $plugins ]] && flags=(-Xswiftc -plugin-path -Xswiftc "$plugins")
exec swift test $flags "$@"
