#!/bin/zsh
set -eu
cd "${0:A:h}/.."
archives=(/Library/Developer/CoreSimulator/Volumes/iOS_*/Library/Developer/CoreSimulator/Profiles/Runtimes/*.simruntime/Contents/Resources/RuntimeRoot/System/Library/PrivateFrameworks/NowPlayingUI.framework(NOn))
dir=""
for candidate in "${archives[@]}"; do
    if [[ -f "$candidate/PlayPauseStop.caar" && -f "$candidate/ForwardBackward.caar" && -f "$candidate/Favorite.caar" ]]; then
        dir="$candidate"
        break
    fi
done
[[ -n "$dir" ]] || { echo "No mounted iOS runtime with NowPlayingUI archives." >&2; exit 1; }
build="$PWD/../../.build/Experimental/Comparison"
mkdir -p "$build"
xcrun clang -mmacosx-version-min=27.0 -fobjc-arc -fmodules -fmodules-cache-path="$build/Clang" -c Comparison/Archive.m -o "$build/Archive.o"
# Generate type information and linker stubs only. The views run from macOS.
target="$(uname -m)-apple-macosx27.0"
for module in MediaCoreUI NowPlayingUI; do
    xcrun swiftc -module-cache-path "$build/Swift" -target "$target" -I "$build" \
        -module-name "$module" -enable-library-evolution -emit-module -emit-tbd \
        -Xfrontend -tbd-install_name -Xfrontend "/System/Library/PrivateFrameworks/$module.framework/$module" \
        "Comparison/Interfaces/$module.swift" -o "$build/$module.swiftmodule"
done
xcrun swiftc -swift-version 6 -target "$target" -I "$build" "$build/MediaCoreUI.tbd" "$build/NowPlayingUI.tbd" \
    -module-cache-path "$build/Swift" -import-objc-header Comparison/Archive.h \
    Comparison/Compare.swift "$build/Archive.o" Motion.swift Content.swift Examples.swift NowPlaying.swift Focus.swift \
    -o "$build/Compare"
exec "$build/Compare" "$dir" "$@"
