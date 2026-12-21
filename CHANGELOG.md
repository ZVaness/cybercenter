# Changelog

## System LoginWindow package installed — 2026-12-21

- Installed the live-renderer package with the user's administrator authorization; the standard macOS installer returned success and registered version 0.2.0.
- Verified installed signatures, root ownership, no group/world-writable code or payload symlinks, and exact preservation of original Desktop content. No static image was reinstalled.
- Installation finished while octa was the unlocked console, with no root LoginWindow session active. Automatic launch and visible live composition remain pending an actual LoginWindow transition; Computer Use refuses interaction while reporting an unfinished previous-session lock. No claim of visible success is made.

## Live system LoginWindow renderer — prepared, 2026-12-21

- Removed the unwanted static login image and restored the originally empty cache. Desktop remains unchanged. Live data, not a still or recording, is the acceptance requirement.
- Added a separate LoginWindow LaunchAgent app using the public AppKit pre-login window property. It loads the real Cybercenter renderer, draws continuously below normal sign-in windows and accepts no keyboard/mouse focus or input. It renders no replacement clock or authentication UI and changes no wallpaper descriptor or authentication policy.
- Restricted display to the known root/on-console/not-logged-in session and configured last account. Added rejection checks for ordinary users, other accounts, missing session fields and logged-in state. The bundled engine supports the forced lock composition and the existing bounded aggregate telemetry file in this explicit pre-login mode.
- Built a nonrelocatable root-authorized installer with system-owned executable paths. Nonprivileged actual-module animation and scope checks pass; expanded package signatures and system-session LaunchAgent configuration are verified. pkgbuild emits four metadata write-permission warnings, but completes, and the extracted executable/bundle signatures verify. The package is prepared, NOT installed: current administrative execution requires a password. Visibility behind the real macOS 27 clock/password controls remains unverified until authorized installation and physical-screen testing.

## Separate static loginwindow image fallback — 2026-12-21

- Recorded photographic evidence that the physical loginwindow still used the original bridge picture despite successful own-session saver/Locked assertion logs. The live result remains unsuccessful; lifecycle logs were insufficient evidence.
- Added a separately labelled still-image installer for only the invoking account's loginwindow cache, with byte verification, private previous-image backup, atomic writes, owner/symlink guards and external-change preservation. No Desktop/Idle descriptor, authentication or existing directory permission is changed.
- Rendered a fresh actual-bundle Cybercenter frame with the soft central treatment and installed it in octa's previously empty image cache. Static telemetry is captured at render time; no live update or current-window reload is claimed. Verified restore of absent/existing images, preservation of explicit user changes, invalid input and symlink rejection. Visual system-loginwindow confirmation remains outstanding.

## Keep the user's Desktop separate from lock presentation — 2026-12-21

- Reverted the shared Desktop selection and restored octa's saved wallpaper. Removed the live Desktop promotion method; startup only recovers a legacy journal if present. Runtime lock activation uses the prewarmed Idle provider and direct confirmed lock-shield event.
- Kept the native clock/password interface entirely under macOS control and retained the soft central treatment.
- Verified signed Swift build, session-state, legacy restore/concurrent-selection and collector checks. Installed for octa. A real foreground lock at 21:12:32 local time logged system saver activation at the lock edge, a native Locked assertion and locked composition in the system host, followed by unlock. Desktop remains on its saved provider; no actual clock/password screenshot was obtained because UI access timed out. Visual confirmation remains outstanding.

## Native lock-edge activation correction — 2026-12-21

- Replaced late Desktop promotion and a 500 ms polling-only trigger with a preselected Desktop route, a retained native Idle surface and direct Darwin lock-shield notifications. Confirmed foreground lock is still required before starting the system saver or requesting Locked presentation.
- Preserve unknown background lock state rather than treating a missing flag as unlock. Restore the original Desktop on explicit removal; the armed route also selects Cybercenter for Desktop between locks.
- Fixed a WallpaperAgent respawn race that accepted a generation caching the previous wallpaper. Drain that generation without a stale exit flush, let launchd restart it, and verify committed route ownership; removed unsupported direct Launch Services launches.
- Added foreground/unlocked, confirmed-locked, background/unknown, missing and foreign-session regression cases. Signed bridge build, route restoration/concurrent-selection and collector checks passed. Installed for octa; both Desktop and Idle remain selected after real service restart. Visible native clock/password playback remains unverified while the physical console is a separate root loginwindow and octa is a background session.

## Soft central treatment on lock — 2026-12-21

- Restored all six panels in the locked presentation, replacing the empty center and side-only layout with a feathered grayscale/dimming treatment beneath native macOS clock/password controls.
- Applied the effect after text and pixel-layer compositing so both receive the same treatment; outer panels and the unlocked saver keep their colors.
- Updated checks to require retained center content, normal presentation after unlock and actual raster desaturation in the native preview host. No authentication UI or security setting was changed.
- Verified 314 Rust tests, warnings-denied Clippy, both actual-bundle lifecycle previews and zero measured RGB channel spread in the central grayscale region. Installed the updated saver for octa; ordinary idle rendering remains colored.

## Lock-screen composition — 2026-12-21

- Added a dedicated locked wallpaper layout: CPU panels on the left, AI processes and alternating memory/GPU on the right, with an empty center reserved for native macOS clock/avatar/password controls.
- Kept the six-panel idle saver and automatically select the composition from own-account lock state and the existing bridge marker. The module draws no fake clock or sign-in UI.
- Added deterministic locked/unlocked preview modes and checks preventing text or RGBA layers from entering the central reserved region, including transitions back to the normal wall.
- Cleared the bottom system-control strip and removed terminal-only navigation hints from the locked composition. Verified 314 Rust tests, warnings-denied Clippy, both actual-bundle render/lifecycle previews and native host loading. Installed for octa; the captured preview is the background only, not a photograph of the native password UI.

## CPU and local AI telemetry dashboard — 2026-12-21

- Reworked the six-panel wall into persistent CPU overview, individual CPU cores, local AI process telemetry, memory and alternating GPU/network/disk I/O; retained one wireframe scene.
- Added aggregate CPU, summed RSS and process counts for Codex app, Codex CLI/tool descendants, Octa gateway and Ollama, plus a distinctly labelled recent-chat update count.
- Added a collector to the existing lock-screen service, a bounded JSON bridge and explicit stale/unavailable states. No task activity is inferred from process presence; no prompts, titles, command arguments or credentials are displayed.
- Added freshness/privacy/error-state tests and process-group/descendant accounting checks. The account-home snapshot path avoids writing into the protected system saver container; permissions remain unchanged.
- Verified 313 Rust tests, warnings-denied Clippy, Swift collector tests, real-bundle rendering/restart/resize, and successful aggregate-file reads inside the system's legacyScreenSaver host. Updated the installed octa service and saver; preview images remain local because they contain live telemetry.

## Per-user native lock-screen agent — 2026-12-16

- Added a per-user LaunchAgent for octa that waits for its own foreground session, promotes only its wallpaper descriptors after a confirmed lock, and requests the system's native locked presentation without changing authentication.
- Added private descriptor journaling, restore after unlock/session departure, crash recovery, current-UID validation, changed-wallpaper preservation and bounded native-presentation retries.
- Added a lifecycle-scoped rendering clock for protected wallpaper hosts, released on stop/detach.
- Verified synthetic route promotion/restoration including explicit Desktop/Idle changes, own-session WallpaperAgent restart, native runtime capability checks, and actual saver rendering/restart/resize. Installed and running for octa; visible lock-screen playback remains unverified while another account owns the console.

## Native lock-screen correction — in progress, 2026-12-16

- Clarified that the 0.1.0 saver selects Idle and does not provide a verified background behind macOS clock/password controls.
- Added an isolated, non-mutating private Wallpaper.framework runtime/surface probe and synthetic descriptor promotion/restoration checks, retaining AuraFlow's MIT attribution for its minimal module interfaces.
- Confirmed native display and idle presentation assertion creation and initialization of Cybercenter by the system's real saver host. No active lock-screen presentation, foreground-session switch or per-account activation is claimed.

## macOS screen saver prototype 0.1.0 — 2026-12-16

- Added a native Apple Silicon `ScreenSaverView` wrapper around the original Cybercenter Rust rendering engine, including direct RGBA-layer compositing and styled text.
- Added six panels with live local system telemetry, rotating hardware pages and OPSEC simulation views at a target 15 FPS, without network acquisition, audio capture or saved credentials.
- Hid hostname, mounted-volume paths and task details from the screen-saver presentation; replaced terminal shortcuts with a macOS sign-in hint.
- Added a signed local build, actual-bundle render/lifecycle smoke check, and per-user installer with private backups and desktop-preserving selection in the modern wallpaper store.
- Corrected the live telemetry OS label on macOS/Windows while preserving Linux demo fixtures.
- Verified 311 Rust tests, warnings-denied Clippy, configuration preservation and native bundle rendering on macOS 27.0.1. Installed and selected for the build account; active-console lock-screen verification is tracked separately.

## Upstream 1.4.0

See the upstream README and Git history for the original Cybercenter release notes.
