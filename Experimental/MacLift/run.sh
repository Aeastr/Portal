#!/bin/sh
set -eu
cd "$(dirname "$0")"
build="$(cd ../.. && pwd -P)/.build/Experimental/MacLift"
app="$build/Lift.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
../build-module.sh -package-name portal -j 4 -swift-version 6 -target "$(uname -m)-apple-macosx15.0" \
    -module-cache-path "$build/ModuleCache" -o "$app/Contents/MacOS/MacLift" \
    ../../Examples/PortalExample/Screens/ExampleDateWheelGeometry.swift \
    ../../Examples/PortalExample/Screens/ExampleWheelGeometry.swift \
    Demo.swift ExampleWheel.swift Checks.swift
if [ "${1:-}" = "--build" ]; then exit 0; fi
exec "$app/Contents/MacOS/MacLift" "$@"
