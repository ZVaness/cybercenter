# Cybercenter Live for macOS ScreenSaver

This fork adds a native Apple Silicon `.saver` bundle using Cybercenter's original Rust renderer. A Swift `ScreenSaverView` composites the existing RGBA panels and terminal text directly through CoreGraphics/AppKit. No terminal emulator or video loop is involved.

Six panels: live system telemetry, OPSEC simulation, wireframe, Matrix, starfield, and plasma. Telemetry cycles through overview, CPU, memory and GPU; OPSEC cycles through its six visual scenes. Target refresh: 15 FPS; hardware sampling: once per second. macOS retains responsibility for password entry and screen locking.

The saver does not instantiate the network FeedManager or audio Capture, read saved Cybercenter config/credentials, or include file/process widgets. Hostname is replaced with `LOCAL MAC`; task data and mounted-volume paths are removed from the presentation snapshot. Upstream hardware acquisition uses native OS APIs plus the system `ioreg` utility for GPU/disk counters. Aggregate performance values remain visible to anyone looking at the display.

## Build and verify

Requires Apple Silicon, Xcode command-line tools and Rust 1.99.0 (the upstream toolchain). The binary deployment target is macOS 14; runtime verified locally on macOS 27.0.1 only. No Intel binary or notarized installer is shipped by this prototype.

```sh
./macos-screensaver/build.sh
./macos-screensaver/smoke.sh
python3 -m unittest discover -s macos-screensaver -p 'test_*.py'
cargo test --locked --all-targets --features native-screensaver
cargo clippy --all-targets --features native-screensaver -- -D warnings
```

The build script also recognizes an isolated toolchain under `~/.local/share/cybercenter-build/`. It does not install Rust itself or change your shell PATH. The saver is ad-hoc signed for local use; signing verification is part of the build. The smoke host loads the actual `.saver`, renders 35 live frames to `dist/screensaver-preview.png`, then exercises restart and a small settings preview. Do not publish that PNG without reviewing the live telemetry it contains.

Full upstream tests may need ordinary host permissions for loopback HTTP test servers, POSIX shared memory and live system counters. A sandbox denial is not a test of those operating-system facilities.

## Install

```sh
./macos-screensaver/install.sh
```

Installs for the invoking account only, at `~/Library/Screen Savers/Cybercenter.saver`. The installer backs up the wallpaper store and any previous saver bundle under `~/Library/Application Support/CybercenterSaver/Backups/`, selects Cybercenter through the macOS 14+ wallpaper store, preserves desktop choices, and reloads only that user's WallpaperAgent. It does not change password requirements, idle timeout, display sleep, or another account's settings.

The wallpaper-store layout is an implementation detail of macOS. `configure.py` verifies the selection on disk, which is distinct from proof that the system displayed it. A background user session can build/render/install successfully without controlling the currently active user's lock screen. Native full-screen activation must be checked in the intended graphical session.

## Local validation, 2026-12-16

- Rust: 311 passed (292 unit, 11 integration, 8 screen); Clippy with warnings denied passed.
- Configuration: one test covering linked desktop preservation and existing per-space overrides passed.
- Actual bundle load, 35 live frames, PNG, stop/start and resize passed; peak smoke-host RSS about 72 MiB.
- Installed and selected for the build account. The active console account differed, so no claim of successful lock-screen display is made from that check alone.

Upstream attribution and MPL-2.0 licensing are retained in the bundle's Resources directory and at repository root.
