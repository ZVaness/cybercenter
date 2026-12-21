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

The agent verifies the session UID against its own UID. It arms both Desktop and Idle **before** the lock edge and keeps an idle native display prepared. The Desktop route stays on Cybercenter between locks, so this also selects it as desktop wallpaper; the exact original Desktop is kept in a private journal for explicit removal. This is required because loginwindow can select Desktop before a delayed notification reaches an application. It does not change any other account's settings.

The bridge listens directly for Darwin `shieldWindowRaised` notifications, polls the own-session lock flag for at most 300 ms, and starts the system saver only after a fresh foreground/locked confirmation. The native Locked assertion reuses the prepared display. The half-second timer is a recovery path, not the primary lock-edge trigger. An explicit unlock switches the retained display back to Idle; background/missing lock flags are unknown rather than false. Authentication remains entirely owned by macOS.

WallpaperAgent is scoped to the invoking graphical session. A generation that respawned during the store transaction is rejected and terminated without flushing its stale store, then launchd starts one that reads the committed descriptors. The bridge never launches this protected system app through Launch Services. An explicit removal restores only still-owned Desktop selections and preserves later user changes and Idle choices.

`--test-routes` checks promotion, restoration, changed Desktop selection and changed Idle selection using synthetic property lists in memory. `--test-agent-refresh` separately tests only the invoking session's WallpaperAgent restart. To disable the lock-screen service while retaining the separately installed idle saver:

```sh
launchctl bootout "gui/$(id -u)/com.zvaness.cybercenter.lockscreen"
"$HOME/Library/Application Support/CybercenterSaver/Runtime/CybercenterLockScreenBridge" --restore
```

The LaunchAgent plist can then be moved out of `~/Library/LaunchAgents/` to prevent loading it again at login.

Verification on 2026-12-21: signed bridge build, synthetic route restoration/concurrent-selection checks, foreground/locked/unknown/foreign session cases, and collector tests pass. Installed for octa; both Desktop and Idle routes remain selected after the actual WallpaperAgent restart, and a native idle display/presentation is retained. The physical console is a separate root loginwindow while octa is in the background. **Visible playback behind native clock/password controls has not yet been verified.** A user must authenticate into octa before an own-session lock transition can be tested; the service cannot authenticate or change the separate system login window. Previews and provider initialization are not end-to-end evidence.

Lock-edge implementation references: [native bridge](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperNativeBridge/NativeLockScreenWallpaperBridge.swift), [Darwin notification wiring](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperNativeBridge/main.swift), [shared Desktop selection and service restart](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperCore/LiveScreenSaverStoreCoordinator.swift), [tri-state session detection](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperCore/LockScreenSession.swift). These are private macOS APIs; compatibility is not guaranteed by Apple.

Minimal private module interfaces are from [AuraFlow](https://github.com/mkanami/AuraFlow/tree/main/macOSApp/Sources/PrivateWallpaperModules), copyright 2026 mkkitsune, MIT; its full license is included in `AuraFlow-LICENSE.txt`. Private interfaces can change between OS releases.
