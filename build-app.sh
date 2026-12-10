#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

destination="${1:-dist}"
app="$destination/eMBS File Generator.app"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

sdk="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
    mkdir -p "$scratch/cache-$arch"
    xcrun swiftc -sdk "$sdk" -target "$arch-apple-macosx13.0" \
        -module-name eMBS -module-cache-path "$scratch/cache-$arch" \
        Sources/eMBS/*.swift -o "$scratch/eMBS-$arch"
done

mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
xcrun lipo -create "$scratch/eMBS-arm64" "$scratch/eMBS-x86_64" -output "$app/Contents/MacOS/eMBS"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
