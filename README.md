# FocusLock
Block chosen apps for a fixed time. One Flutter codebase → Windows + Android.

## Build on GitHub
1. Push this folder to a GitHub repo (branch `main`).
2. Go to **Actions → Build FocusLock** (runs automatically on push).
3. Download artifacts: `FocusLock-android-apk` and `FocusLock-windows`.

## Build locally
    ./setup.sh
    cd app && flutter run -d windows   # or an Android device

## How blocking works
**Android** – Accessibility service sends blocked apps back to Home; uninstalling is allowed any time.
**Windows** – a hidden PowerShell watchdog kills blocked .exe files and relaunches FocusLock if it is killed;
the window's close button only minimizes during a session.

## Limits (be honest with yourself)
- Android: needs the accessibility permission once. Uninstalling or disabling the service ends blocking.
- Windows: an admin user can kill PowerShell or uninstall; this is a self-discipline tool, not a security boundary.
- iOS needs Apple's Screen Time API + a special entitlement (not included).
