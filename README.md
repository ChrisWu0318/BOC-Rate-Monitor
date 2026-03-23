# BOC-Rate-Monitor

A macOS menu bar app for monitoring Bank of China FX rates in real time.

## Features

- Menu bar live quote: `flag + selling rate + trend arrow`
- Currency switcher (AUD, USD, EUR, GBP, JPY, HKD, CAD, NZD)
- Alert engine:
  - side: buying/selling
  - trigger: drop below / rise above
  - local notifications
- 7-day history persistence
- Export:
  - 7-day CSV data
  - 7-day trend + linear regression PNG
- Main dashboard window with interactive chart
- Launch at login toggle

## Build & Run

```bash
swift run
```

## Release Packaging

One-step release build:

```bash
bash scripts/release.sh
```

Artifacts are generated at:

- `dist-release/BOC-Rate-Monitor.app`
- `dist-release/BOC-Rate-Monitor-1.0.0.dmg`

Optional environment variables:

```bash
VERSION=1.0.1 bash scripts/release.sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" bash scripts/release.sh
```

## Publish on GitHub Releases

1. Create a GitHub repo and push source code.
2. Create a new release tag (for example `v1.0.1`).
3. Upload `dist-release/BOC-Rate-Monitor-<version>.dmg` as a release asset.

For public distribution without Gatekeeper warnings, use Developer ID signing and Apple notarization.

## Install Without Apple Developer Signing

If you distribute the app with ad-hoc signing, users can still install it manually:

1. Download the DMG and drag `BOC-Rate-Monitor.app` to `Applications`.
2. First launch with right-click (or Control-click) -> `Open` -> `Open`.
3. If blocked, open `System Settings -> Privacy & Security` and click `Open Anyway`.
4. In app menu, click `Request Notification Permission` to enable notifications.

Advanced users can run:

```bash
xattr -dr com.apple.quarantine "/Applications/BOC-Rate-Monitor.app"
open "/Applications/BOC-Rate-Monitor.app"
```

