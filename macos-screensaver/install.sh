#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source_bundle="$PWD/dist/Cybercenter.saver"
target_bundle="$HOME/Library/Screen Savers/Cybercenter.saver"
codesign --verify --strict "$source_bundle"
backup_dir="$HOME/Library/Application Support/CybercenterSaver/Backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$HOME/Library/Screen Savers" "$backup_dir"
chmod 700 "$backup_dir"
if [[ -d "$target_bundle" ]]; then
  ditto "$target_bundle" "$backup_dir/Cybercenter.saver"
fi
ditto "$source_bundle" "$target_bundle"
codesign --verify --strict "$target_bundle"
python3 macos-screensaver/configure.py --apply
# WallpaperAgent caches the selection. Reload only this user's agent.
killall -u "$(id -un)" WallpaperAgent 2>/dev/null || true
python3 macos-screensaver/configure.py
printf 'Installed and selected: %s\n' "$target_bundle"
