# Native lock-screen integration probe

The `.saver` release 0.1.0 only selected the **Idle** route. This does not fulfill the original requirement of a live background behind the actual macOS clock and password controls.

This directory begins the correction by isolating the private `Wallpaper.framework` display/presentation interfaces used by macOS. It reuses the existing renderer, without replacing authentication UI or placing a simulated login window on screen.

```sh
./macos-lockscreen/build.sh
./dist/CybercenterLockScreenBridge --probe
./dist/CybercenterLockScreenBridge --prewarm
```

Both modes are non-mutating: probe checks symbols and the invoking user's session; prewarm requests an idle wallpaper display surface, then releases it. Neither locks the Mac, changes wallpaper descriptors, alters credentials or installs a background service. Running without a mode does not activate anything.

`--test-routes` checks the proposed descriptor promotion and restoration against synthetic property lists in memory. These functions are preparation for the lock-screen handoff, not an activated integration. Real per-account activation, cache refresh, lock/unlock lifecycle and recovery remain to be implemented and validated in the intended active console session.

Verified on the development machine: required symbols resolve; native display and idle presentation assertions succeed; the system's `legacyScreenSaver` host initializes `CybercenterSaverView` with `preview=false`. This is proof of provider loading, **not** proof of successful locked-screen presentation. The invoking account was a background session, so foreground lock/unlock was not attempted.

Minimal private module interfaces are from [AuraFlow](https://github.com/mkanami/AuraFlow/tree/main/macOSApp/Sources/PrivateWallpaperModules), copyright 2026 mkkitsune, MIT; its full license is included in `AuraFlow-LICENSE.txt`. Private interfaces can change between OS releases.
