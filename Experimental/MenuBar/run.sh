#!/bin/sh
set -eu
cd "$(dirname "$0")"
build="$(cd ../.. && pwd -P)/.build/Experimental/MenuBar"
app="$build/PortalMenuBar.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
../build-module.sh -swift-version 6 -target "$(uname -m)-apple-macosx27.0" \
    -module-cache-path "$build/ModuleCache" -o "$app/Contents/MacOS/PortalMenuBar" \
    App.swift PanelPresentation.swift Motion.swift Content.swift Examples.swift NowPlaying.swift Focus.swift
case "${1:-}" in
    --build) exit 0 ;;
    --check) exec "$app/Contents/MacOS/PortalMenuBar" --check ;;
    "") exec open "$app" ;;
    *) echo "Usage: $0 [--build|--check]" >&2; exit 1 ;;
esac
