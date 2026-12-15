#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -d "$HOME/.local/share/cybercenter-build/cargo/bin" ]]; then
  export CARGO_HOME="$HOME/.local/share/cybercenter-build/cargo"
  export RUSTUP_HOME="$HOME/.local/share/cybercenter-build/rustup"
  export PATH="$CARGO_HOME/bin:$PATH"
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo build --locked --release --lib --features native-screensaver
bundle="$PWD/dist/Cybercenter.saver"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp macos-screensaver/Info.plist "$bundle/Contents/Info.plist"
cp LICENSE NOTICE "$bundle/Contents/Resources/"
xcrun swiftc -swift-version 5 -O -emit-library -module-name CybercenterSaver \
  -target arm64-apple-macos14.0 -Xlinker -bundle \
  -import-objc-header macos-screensaver/Bridge.h \
  macos-screensaver/CybercenterSaver.swift target/release/libcybercenter.a \
  -framework AppKit -framework ScreenSaver -framework CoreAudio -framework AudioToolbox \
  -framework CoreFoundation -framework IOKit -framework Security -framework SystemConfiguration \
  -o "$bundle/Contents/MacOS/Cybercenter"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
printf 'Built: %s\n' "$bundle"
