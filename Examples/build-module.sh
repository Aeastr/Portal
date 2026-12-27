#!/bin/sh
set -eu
root="$(cd "$(dirname "$0")/.." && pwd -P)"
swift build --package-path "$root" --target Portal >&2
module="$(swift build --package-path "$root" --show-bin-path)"
# Swift Build emits one object, while SwiftPM's native builder emits one per file.
if [ -f "$module/Portal.o" ]; then
    set -- "$module/Portal.o" "$@"
else
    set -- "$module"/Portal.build/*.swift.o "$@"
fi
exec xcrun swiftc -I "$module" -I "$module/Modules" "$@"
