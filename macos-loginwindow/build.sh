#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD/dist/loginwindow-package-root"
app="$root/Library/Application Support/CybercenterLoginBackground/CybercenterLoginBackground.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/PlugIns" "$root/Library/LaunchAgents"
ditto --noextattr --norsrc dist/Cybercenter.saver "$app/Contents/PlugIns/Cybercenter.saver"
xcrun clang -fobjc-arc -O2 -target arm64-apple-macos14.0 macos-loginwindow/main.m -framework AppKit -framework ScreenSaver -o "$app/Contents/MacOS/CybercenterLoginBackground"
python3 - "$app" "$root" <<'PY'
import os, pathlib, plistlib, pwd, sys
app, root = map(pathlib.Path, sys.argv[1:])
account = pwd.getpwuid(os.getuid())
info = {'CFBundleIdentifier':'com.zvaness.cybercenter.loginbackground', 'CFBundleExecutable':'CybercenterLoginBackground',
        'CFBundleName':'CybercenterLoginBackground', 'CFBundlePackageType':'APPL', 'CFBundleVersion':'1',
        'CFBundleShortVersionString':'0.2.0', 'LSUIElement':True, 'LSMinimumSystemVersion':'14.0'}
config = {'TargetAccount':account.pw_name, 'TelemetryHome':account.pw_dir}
agent = {'Label':'com.zvaness.cybercenter.loginbackground', 'LimitLoadToSessionType':'LoginWindow',
         'ProgramArguments':['/Library/Application Support/CybercenterLoginBackground/CybercenterLoginBackground.app/Contents/MacOS/CybercenterLoginBackground'],
         'RunAtLoad':True, 'KeepAlive':True, 'ThrottleInterval':30, 'ProcessType':'Interactive'}
for path, value in [(app/'Contents/Info.plist',info), (app/'Contents/Resources/Configuration.plist',config),
                    (root/'Library/LaunchAgents/com.zvaness.cybercenter.loginbackground.plist',agent)]:
    path.write_bytes(plistlib.dumps(value))
PY
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/CybercenterLoginBackground" --check
# Strip build-only extended attributes; preserve the on-disk code signatures.
xattr -cr "$root"
pkgbuild --analyze --root "$root" dist/loginwindow-components.plist
python3 - <<'PY'
import pathlib, plistlib
p = pathlib.Path('dist/loginwindow-components.plist')
items = plistlib.loads(p.read_bytes())
for item in items:
    item['BundleIsRelocatable'] = False
p.write_bytes(plistlib.dumps(items))
PY
COPYFILE_DISABLE=1 pkgbuild --root "$root" --component-plist dist/loginwindow-components.plist --ownership recommended --identifier com.zvaness.cybercenter.loginbackground \
  --version 0.2.0 --scripts macos-loginwindow/package-scripts --install-location / dist/CybercenterLoginBackground.pkg
printf 'Prepared system LoginWindow package; NOT installed. Administrator approval required.\n'
