#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

developer_dir=$(xcode-select -p)
if [[ $developer_dir == */CommandLineTools ]]; then
    lib=$developer_dir/Library/Developer
    exec swift test \
        -Xswiftc -F -Xswiftc "$lib/Frameworks" \
        -Xlinker -rpath -Xlinker "$lib/Frameworks" \
        -Xlinker -rpath -Xlinker "$lib/usr/lib" "$@"
fi
exec swift test "$@"
