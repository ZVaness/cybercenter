# Live system LoginWindow background

This target addresses the separate **root LoginWindow session** photographed on
the physical display. The per-user Wallpaper.framework assertions did not change
that window. Static images and recordings do not satisfy this target.

The app loads the actual Cybercenter rendering engine, updates its live system
telemetry and renders six panels at 15 FPS. It uses AppKit's public
[`NSWindow.canBecomeVisibleWithoutLogin`](https://developer.apple.com/documentation/appkit/nswindow/canbecomevisiblewithoutlogin)
in a `LoginWindow` LaunchAgent, with a window below normal system sign-in windows.
It draws no authentication UI, cannot become the key window and ignores mouse
events. Desktop/Idle wallpaper selections and authentication settings are not
changed. Whether this window level is visible behind macOS 27's native clock and
password surface requires an actual installed test; a successful build does not
prove that layering.

The app is loaded only in LoginWindow, checks its own root/on-console/not-logged-in
session, and displays only when `lastUserName` matches the configured account.
It hides and stops rendering when that check no longer holds. CPU data is sampled
live. The existing account collector supplies bounded allowlisted AI process
aggregates; a stale collector is shown as unavailable. No passwords, prompts,
chat titles, event input, network server or remote-control interface is added.

## Build and installation

```sh
./macos-screensaver/build.sh
bash macos-loginwindow/build.sh
```

The package is `dist/CybercenterLoginBackground.pkg`. Building it does not install
or grant privileges. Installation requires the normal macOS administrator
authorization because its app and LaunchAgent are placed under `/Library`.
The package installs root-owned, non-user-writable code and loads the currently
active LoginWindow bootstrap domain, or waits for the next one if none is active.
It does not load executable code from the user's home directory. Only the known
aggregate JSON file is read there. This is a new privileged display process;
the package must be reviewed and explicitly authorized before installation.

`--check` loads and animates the bundled module without displaying a window or
requiring root. The ordinary executable refuses non-root operation. A real test
must confirm moving telemetry behind the original system clock/password controls,
normal password entry, preservation of Desktop and a second login-window cycle.

Status on 2026-12-21: installed successfully with administrator authorization. Package receipt, root ownership/non-writable code and expanded/installed code signatures verified. Original Desktop selections remain identical. No root LoginWindow session was active after installation, so automatic launch and appearance behind the native clock/password controls are still unverified. Computer Use currently refuses the transition with a previous-session-lock-in-progress message; waiting for a real LoginWindow transition.
