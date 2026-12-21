# Native lock-screen integration

The `.saver` release 0.1.0 only selected the **Idle** route. This does not fulfill the original requirement of a live background behind the actual macOS clock and password controls.

**Observed failure:** a later photograph of the physical loginwindow still showed the original bridge background despite the own-session saver/Locked assertion logs. Those logs do not establish that the separate physical loginwindow chose this provider. The live route does not satisfy the requested visible result as verified so far.

**Current requested implementation:** [live system LoginWindow renderer](../macos-loginwindow/README.md). The static fallback below was removed from octa on the user's explicit clarification and is not an acceptable replacement. Its installer remains only for traceable rollback history, not as the active solution.

A separate **static** loginwindow fallback writes a rendered Cybercenter frame only to the invoking account's `/Library/Caches/Desktop Pictures/<GeneratedUID>/lockscreen.png`. This is not a live dashboard: the numbers are those captured at render time. It does not modify Desktop/Idle descriptors, authentication, directory permissions or other accounts. The previous image is backed up privately, and restore refuses to overwrite an external change.

```sh
./macos-screensaver/smoke.sh --lock
python3 macos-lockscreen/login-background.py --apply dist/lockscreen-preview.png
# Revert only the still cache if it is still owned by Cybercenter:
python3 macos-lockscreen/login-background.py --restore
python3 -m unittest discover -s macos-lockscreen -p 'test_*.py'
```

Temporarily installed for octa on 2026-12-21, then removed and the originally empty cache restored. It has **not** yet been visually confirmed in a newly opened system loginwindow; writing the cache is not proof that the currently open loginwindow reloaded it. The cache's role is also documented in [Animated's macOS 26/27 implementation notes](https://github.com/vlzuiev/animated/blob/master/docs/CONTRIBUTING.md#the-still-image). Neither this still fallback nor the experimental bridge should be reported as a completed live lock-screen integration.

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

The agent verifies the session UID against its own UID. Runtime activation **never writes Desktop**: the user's desktop wallpaper stays selected. It retains a native Idle display using the separately selected screen saver provider and listens directly for Darwin `shieldWindowRaised` notifications. After a fresh foreground/locked confirmation (within a bounded 300 ms poll), it starts the system saver before loginwindow chooses the background and reuses that display for the native Locked assertion. The half-second timer is a recovery path, not the primary lock-edge trigger. Authentication remains entirely owned by macOS.

An explicit unlock switches the retained display back to Idle; background/missing lock flags are unknown rather than false. Startup restores any Desktop journal left by the abandoned shared-desktop implementation. Its live Desktop promotion method has been removed. Legacy recovery restores only still-owned Desktop selections and preserves later user changes and Idle choices.

WallpaperAgent is scoped to the invoking graphical session. For legacy journal recovery, a generation that respawned during a store transaction is rejected and terminated without flushing its stale store, then launchd starts one that reads the committed descriptors. The bridge never launches this protected system app through Launch Services.

`--test-routes` checks promotion, restoration, changed Desktop selection and changed Idle selection using synthetic property lists in memory. `--test-agent-refresh` separately tests only the invoking session's WallpaperAgent restart. To disable the lock-screen service while retaining the separately installed idle saver:

```sh
launchctl bootout "gui/$(id -u)/com.zvaness.cybercenter.lockscreen"
"$HOME/Library/Application Support/CybercenterSaver/Runtime/CybercenterLockScreenBridge" --restore
```

The LaunchAgent plist can then be moved out of `~/Library/LaunchAgents/` to prevent loading it again at login.

Verification on 2026-12-21: signed bridge build, synthetic route restoration/concurrent-selection checks, foreground/locked/unknown/foreign session cases, and collector tests pass. Installed for octa; Desktop was restored to its saved descriptor and remains separate from the Cybercenter Idle route. A real foreground lock was triggered through the standard macOS keyboard shortcut at 21:12:32 local time. System logs show the saver start at the confirmed lock edge, native Locked assertion, and locked composition in the real `legacyScreenSaver` host, followed by an unlock. These are actual lock lifecycle observations, not previews. **The protected clock/password window itself could not be captured through the available UI tool (timeout), so visible background behind those controls still lacks image confirmation.** No credentials or authentication settings were changed.

Lock-edge implementation references: [native bridge](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperNativeBridge/NativeLockScreenWallpaperBridge.swift), [Darwin notification wiring](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperNativeBridge/main.swift), [shared Desktop selection and service restart](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperCore/LiveScreenSaverStoreCoordinator.swift), [tri-state session detection](https://github.com/mkanami/AuraFlow/blob/main/macOSApp/Sources/AuraWallpaperCore/LockScreenSession.swift). These are private macOS APIs; compatibility is not guaranteed by Apple.

Minimal private module interfaces are from [AuraFlow](https://github.com/mkanami/AuraFlow/tree/main/macOSApp/Sources/PrivateWallpaperModules), copyright 2026 mkkitsune, MIT; its full license is included in `AuraFlow-LICENSE.txt`. Private interfaces can change between OS releases.
