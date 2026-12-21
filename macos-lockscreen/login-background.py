#!/usr/bin/env python3
"""Install a STILL in the invoking account's loginwindow image cache.

This does not change Desktop/Idle descriptors and does not provide live data.
It is a separate fallback for loginwindow, not proof of visible presentation.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import pwd
import subprocess
import tempfile


def digest(data):
    return hashlib.sha256(data).hexdigest()


def atomic_write(path, data, mode):
    fd, temporary = tempfile.mkstemp(prefix=".cybercenter-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            os.fchmod(stream.fileno(), mode)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def install(target, support, image):
    if not image.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("The background must be a rendered PNG")
    if target.is_symlink() or target.parent.is_symlink():
        raise ValueError("Refusing a symlinked login cache")
    if target.parent.stat().st_uid != os.getuid():
        raise ValueError("The login cache is not owned by the invoking account")
    support.mkdir(mode=0o700, parents=True, exist_ok=True)
    journal = support / "login-background.json"
    if journal.exists():
        saved = json.loads(journal.read_text())
        if not target.exists() or digest(target.read_bytes()) != saved["installed_sha256"]:
            raise ValueError("Login background changed outside Cybercenter; preserving it")
    else:
        saved = {"had_image": target.exists(), "previous_mode": None}
        if target.exists():
            saved["previous_mode"] = target.stat().st_mode & 0o777
            atomic_write(support / "login-background.previous.png", target.read_bytes(), 0o600)
    saved["installed_sha256"] = digest(image)
    # Journal before replacing the image; both files are atomically written.
    atomic_write(journal, json.dumps(saved).encode(), 0o600)
    atomic_write(target, image, 0o644)


def restore(target, support):
    journal = support / "login-background.json"
    saved = json.loads(journal.read_text())
    if target.is_symlink() or not target.exists() or digest(target.read_bytes()) != saved["installed_sha256"]:
        raise ValueError("Login background changed outside Cybercenter; preserving it")
    if saved["had_image"]:
        atomic_write(target, (support / "login-background.previous.png").read_bytes(), saved["previous_mode"])
    else:
        target.unlink()
    journal.unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--apply", type=Path)
    action.add_argument("--restore", action="store_true")
    args = parser.parse_args()
    if os.getuid() == 0:
        raise SystemExit("Run as the intended account, not root")
    result = subprocess.check_output(["/usr/bin/dscl", "-plist", ".", "-read", "/Users/" + pwd.getpwuid(os.getuid()).pw_name, "GeneratedUID"])
    record = plistlib.loads(result)
    generated_uid = record["dsAttrTypeStandard:GeneratedUID"][0]
    target = Path("/Library/Caches/Desktop Pictures") / generated_uid / "lockscreen.png"
    support = Path.home() / "Library/Application Support/CybercenterSaver"
    if args.restore:
        restore(target, support)
        print("Restored only the still loginwindow cache owned by Cybercenter")
    else:
        image = args.apply.read_bytes()
        install(target, support, image)
        if target.read_bytes() != image:
            raise SystemExit("Image verification failed")
        print("Installed and byte-verified STILL loginwindow image; Desktop unchanged; visible display unverified")


if __name__ == "__main__":
    main()
