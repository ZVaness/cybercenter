#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(id -u)" != 0 ]] || { echo 'Run as the intended login account, not root.' >&2; exit 1; }
label=com.zvaness.cybercenter.lockscreen
support="$HOME/Library/Application Support/CybercenterSaver"
agent_dir="$HOME/Library/LaunchAgents"
runtime="$support/Runtime"
codesign --verify --strict dist/CybercenterLockScreenBridge
codesign --verify --strict dist/Cybercenter.saver
./dist/CybercenterLockScreenBridge --probe
mkdir -p "$runtime" "$agent_dir" "$support/Backups"
chmod 700 "$support" "$runtime" "$support/Backups"
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
backup="$support/Backups/lockscreen-$(date +%Y%m%d-%H%M%S)"
mkdir -m 700 "$backup"
if [[ -d "$HOME/Library/Screen Savers/Cybercenter.saver" ]]; then
  ditto "$HOME/Library/Screen Savers/Cybercenter.saver" "$backup/Cybercenter.saver"
fi
if [[ -f "$agent_dir/$label.plist" ]]; then cp "$agent_dir/$label.plist" "$backup/"; fi
mkdir -p "$HOME/Library/Screen Savers"
ditto dist/Cybercenter.saver "$HOME/Library/Screen Savers/Cybercenter.saver"
# Release only this account's cached plug-in executable after an update.
killall -u "$(id -un)" legacyScreenSaver 2>/dev/null || true
cp dist/CybercenterLockScreenBridge "$runtime/CybercenterLockScreenBridge.new"
chmod 700 "$runtime/CybercenterLockScreenBridge.new"
mv "$runtime/CybercenterLockScreenBridge.new" "$runtime/CybercenterLockScreenBridge"
python3 - "$runtime" "$agent_dir/$label.plist" "$support" <<'PY'
import os, plistlib, sys
from pathlib import Path
runtime, plist, support = map(Path, sys.argv[1:])
data = {
    'Label': 'com.zvaness.cybercenter.lockscreen',
    'ProgramArguments': [str(runtime / 'CybercenterLockScreenBridge'), '--watch'],
    'RunAtLoad': True, 'KeepAlive': True, 'ThrottleInterval': 15,
    'LimitLoadToSessionType': 'Aqua', 'ProcessType': 'Background',
    'StandardOutPath': str(support / 'lockscreen-agent.stdout.log'),
    'StandardErrorPath': str(support / 'lockscreen-agent.stderr.log'),
}
with plist.open('wb') as f: plistlib.dump(data, f)
os.chmod(plist, 0o600)
for name in ['lockscreen-agent.stdout.log', 'lockscreen-agent.stderr.log']:
    path = support / name
    path.touch(exist_ok=True)
    os.chmod(path, 0o600)
PY
plutil -lint "$agent_dir/$label.plist"
launchctl bootstrap "gui/$(id -u)" "$agent_dir/$label.plist"
launchctl print "gui/$(id -u)/$label"
printf 'Installed per-user lock-screen agent for %s. Password and other users unchanged.\n' "$(id -un)"
