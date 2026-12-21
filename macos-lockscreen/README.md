# Native lock-screen integration

The `.saver` release 0.1.0 only selected the **Idle** route. This does not fulfill the original requirement of a live background behind the actual macOS clock and password controls.

The per-user agent in this directory uses the private `Wallpaper.framework` display/presentation interfaces used by macOS. It reuses the existing renderer, without replacing authentication UI or placing a simulated login window on screen.

```sh
./macos-lockscreen/build.sh
./dist/CybercenterLockScreenBridge --probe
./dist/CybercenterLockScreenBridge --prewarm
./macos-lockscreen/install.sh
```

Probe and prewarm are non-mutating: probe checks symbols and the invoking user's session; prewarm requests an idle wallpaper display surface, then releases it. Neither locks the Mac, changes wallpaper descriptors or alters credentials. Running without a mode does not activate anything.

The installer updates the local saver and installs `com.zvaness.cybercenter.lockscreen` in the invoking user's LaunchAgents. Its executable, status and private logs are stored in `~/Library/Application Support/CybercenterSaver/`. It runs `--watch` at login and after crashes. It neither switches users nor initiates a lock from an unlocked session.

The same service also publishes allowlisted local AI process CPU/RSS/count aggregates every 15 seconds. `--collect-agents` publishes one snapshot and `--test-agents` runs synthetic process-group/descendant/error-state tests. Details and limits are documented in the saver README. No additional background service or network endpoint is added.

The provider retains the full six-panel wall during a lock and softly desaturates/darkens the center under the native clock and sign-in controls. It no longer cuts out a blank central region. The ordinary idle saver retains its original colors. The native clock, avatar and password controls remain managed by macOS; the module draws no replacement login UI. Locked/unlocked wallpaper previews can be generated without locking the active desktop; they deliberately omit the system controls.

The agent verifies the session UID against its own UID. It waits while that account is in the background or session state is unknown. On a confirmed foreground lock, it journals the exact Desktop descriptors, stops its own WallpaperAgent, promotes the Desktop route to Cybercenter, restarts that agent and acquires a native locked presentation. The request to refresh the system saver is guarded by a fresh foreground/locked-state check. The normal password controls remain owned by macOS.

After unlock or departure from the console, it releases the native presentation and restores Desktop descriptors still owned by Cybercenter. Explicit user wallpaper changes win, and Idle choices are not overwritten during restoration. A journal surviving a crash is recovered on the next confirmed unlocked/background session. Backups/journals stay private and are not included in the repository.

`--test-routes` checks promotion, restoration, changed Desktop selection and changed Idle selection using synthetic property lists in memory. `--test-agent-refresh` separately tests only the invoking session's WallpaperAgent restart. To disable the lock-screen service while retaining the separately installed idle saver:

```sh
launchctl bootout "gui/$(id -u)/com.zvaness.cybercenter.lockscreen"
"$HOME/Library/Application Support/CybercenterSaver/Runtime/CybercenterLockScreenBridge" --restore
```

The LaunchAgent plist can then be moved out of `~/Library/LaunchAgents/` to prevent loading it again at login.

Verified on the development machine: required symbols resolve; native display and idle presentation assertions succeed; the system's `legacyScreenSaver` host initializes `CybercenterSaverView` with `preview=false`. This is proof of provider loading, **not** proof of successful locked-screen presentation. The invoking account was a background session, so foreground lock/unlock was not attempted.

Installed and running for `octa`, with status `waiting-for-octa-console`; the active physical console belongs to another account. The agent's foreground lock/unlock handoff and visible background behind clock/password controls still require end-to-end verification in octa's console session. This experimental integration relies on private APIs; successful installation must not be described as confirmed visible playback.

Minimal private module interfaces are from [AuraFlow](https://github.com/mkanami/AuraFlow/tree/main/macOSApp/Sources/PrivateWallpaperModules), copyright 2026 mkkitsune, MIT; its full license is included in `AuraFlow-LICENSE.txt`. Private interfaces can change between OS releases.
