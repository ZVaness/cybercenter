#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcrun clang -fobjc-arc macos-screensaver/smoke.m -framework AppKit -framework ScreenSaver -o dist/saver-smoke
if [[ "${1:-}" == "--lock" ]]; then
  ./dist/saver-smoke "$PWD/dist/Cybercenter.saver" "$PWD/dist/lockscreen-preview.png" --lock
else
  ./dist/saver-smoke "$PWD/dist/Cybercenter.saver" "$PWD/dist/screensaver-preview.png"
fi
