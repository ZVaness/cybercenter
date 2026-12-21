#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
sdk="$(xcrun --show-sdk-path)"
xcrun swiftc -swift-version 5 -O -target arm64-apple-macos14.0 \
  -I macos-lockscreen/PrivateModules \
  -F "$sdk/System/Library/PrivateFrameworks" \
  -Xlinker -rpath -Xlinker /System/Library/PrivateFrameworks \
  -framework AppKit -framework QuartzCore -framework Wallpaper -framework WallpaperTypes \
  macos-lockscreen/LockScreenBridge.swift macos-lockscreen/LockScreenRoutes.swift macos-lockscreen/AgentTelemetry.swift macos-lockscreen/main.swift \
  -o dist/CybercenterLockScreenBridge
codesign --force --sign - dist/CybercenterLockScreenBridge
./dist/CybercenterLockScreenBridge --probe
./dist/CybercenterLockScreenBridge --test-routes
./dist/CybercenterLockScreenBridge --test-session
./dist/CybercenterLockScreenBridge --test-agents
