#!/bin/sh
# Compiles the app's platform-neutral 3D code for this Mac and draws it.
set -e
cd "$(dirname "$0")/../.."
OUT="${1:-build/render}"
mkdir -p build
swiftc -O -wmo -swift-version 5 -o build/render-tool tools/render/main.swift HumanomeApp/Data/Atlas.swift HumanomeApp/Body/BodyGeometry.swift HumanomeApp/Body/BodyScene.swift
./build/render-tool Generated "$OUT"
