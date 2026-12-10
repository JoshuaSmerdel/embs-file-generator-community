#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
xcrun swiftc -module-cache-path "$scratch/cache" Sources/eMBS/FlatFile.swift Tests/main.swift -o "$scratch/verify-flat-file"
"$scratch/verify-flat-file"
