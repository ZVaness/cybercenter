#!/usr/bin/env python3
"""Select this saver in the macOS 14+ wallpaper store; preserve desktop content.

Private backups are outside the repository. Never alter authentication or sleep.
"""
import argparse
import copy
import datetime
import os
from pathlib import Path
import plistlib
import tempfile


def configured(root, saver):
    result = copy.deepcopy(root)
    config = plistlib.dumps({"module": {"relative": saver.as_uri()}}, fmt=plistlib.FMT_BINARY)
    choice = {"Provider": "com.apple.wallpaper.choice.screen-saver", "Configuration": config, "Files": []}
    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)

    def update(scope):
        if "Linked" in scope:
            scope.setdefault("Desktop", copy.deepcopy(scope.pop("Linked")))
            scope["Type"] = "individual"
        scope["Idle"] = {"Content": {"Choices": [choice], "Shuffle": "$null", "EncodedOptionValues": "$null"}, "LastSet": now, "LastUse": now}

    for name in ("AllSpacesAndDisplays", "SystemDefault"):
        scope = result.get(name)
        if isinstance(scope, dict):
            update(scope)

    def visit(obj):
        if isinstance(obj, dict):
            if any(k in obj for k in ("Desktop", "Linked", "Idle")):
                update(obj)
            else:
                for v in obj.values():
                    visit(v)
        elif isinstance(obj, list):
            for v in obj:
                visit(v)

    for name in ("Displays", "Spaces"):
        visit(result.get(name, {}))
    return result


def selected(root, saver):
    try:
        choices = root["AllSpacesAndDisplays"]["Idle"]["Content"]["Choices"]
        return any(plistlib.loads(c["Configuration"])["module"]["relative"] == saver.as_uri() for c in choices)
    except (KeyError, TypeError, plistlib.InvalidFileException):
        return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    home = Path.home()
    saver = home / "Library/Screen Savers/Cybercenter.saver"
    store = home / "Library/Application Support/com.apple.wallpaper/Store/Index.plist"
    raw = store.read_bytes()
    root = plistlib.loads(raw)
    if not args.apply:
        if not selected(root, saver):
            raise SystemExit("Cybercenter is not selected")
        print("Verified wallpaper store selects Cybercenter")
        return
    if not saver.is_dir():
        raise SystemExit("Install the saver before selecting it")
    new = configured(root, saver)
    assert selected(new, saver)
    for name in ("AllSpacesAndDisplays", "SystemDefault"):
        if isinstance(root.get(name), dict):
            old_desktop = root[name].get("Desktop", root[name].get("Linked"))
            assert new[name].get("Desktop") == old_desktop
    backups = home / "Library/Application Support/CybercenterSaver/Backups"
    backups.mkdir(mode=0o700, parents=True, exist_ok=True)
    backup = backups / (datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f") + "-wallpaper.plist")
    with backup.open("xb") as f:
        os.chmod(backup, 0o600)
        f.write(raw)
    if store.read_bytes() != raw:
        raise SystemExit("Wallpaper changed concurrently; no settings were overwritten")
    fd, temp = tempfile.mkstemp(prefix=".cybercenter-", dir=store.parent)
    try:
        with os.fdopen(fd, "wb") as f:
            plistlib.dump(new, f, fmt=plistlib.FMT_BINARY)
        os.replace(temp, store)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
    print("Selected Cybercenter; desktop preserved; private backup:", backup)


if __name__ == "__main__":
    main()
