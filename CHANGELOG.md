# Changelog

## macOS screen saver prototype 0.1.0 — 2026-12-16

- Added a native Apple Silicon `ScreenSaverView` wrapper around the original Cybercenter Rust rendering engine, including direct RGBA-layer compositing and styled text.
- Added six panels with live local system telemetry, rotating hardware pages and OPSEC simulation views at a target 15 FPS, without network acquisition, audio capture or saved credentials.
- Hid hostname, mounted-volume paths and task details from the screen-saver presentation; replaced terminal shortcuts with a macOS sign-in hint.
- Added a signed local build, actual-bundle render/lifecycle smoke check, and per-user installer with private backups and desktop-preserving selection in the modern wallpaper store.
- Corrected the live telemetry OS label on macOS/Windows while preserving Linux demo fixtures.
- Verified 311 Rust tests, warnings-denied Clippy, configuration preservation and native bundle rendering on macOS 27.0.1. Installed and selected for the build account; active-console lock-screen verification is tracked separately.

## Upstream 1.4.0

See the upstream README and Git history for the original Cybercenter release notes.
