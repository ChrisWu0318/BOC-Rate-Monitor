# BOC-Rate-Monitor

[中文说明](README.md)

A lightweight macOS menu bar app for tracking Bank of China FX rates in real time.  
See `currency + selling rate + trend arrow` directly from your menu bar.

## Product Highlights

- **Live menu bar quote**: selling rate with trend symbol (↑ / ↓ / →)
- **Fast currency switching**: AUD / USD / EUR / GBP / JPY / HKD / CAD / NZD
- **Smart alerts**: notify on drop-below / rise-above thresholds
- **Visual dashboard**: 7-day chart with linear regression trend line
- **Export ready**: one-click CSV + PNG export for analysis
- **Launch at login**: built-in startup toggle

## Best For

- Students waiting for better exchange rates before paying tuition
- Users preparing cross-border transfers
- Anyone tracking FX movement over time

## Tested Environment

- **OS**: macOS 26.4 (Darwin 25.4.0)
- **Chip**: Apple Silicon (arm64)

## Install

Download the `.dmg` from GitHub Releases, drag app to `Applications`, and launch.

### If App Is Not Developer-ID Signed

1. First launch: right-click (or Control-click) `BOC-Rate-Monitor.app` -> `Open` -> `Open`
2. If blocked, open: `System Settings -> Privacy & Security` and click `Open Anyway`
3. In app, click `Request Notification Permission` to enable alerts

Advanced users can run:

```bash
xattr -dr com.apple.quarantine "/Applications/BOC-Rate-Monitor.app"
open "/Applications/BOC-Rate-Monitor.app"
```

## Open Source

- License: MIT
- Contributions are welcome (Issues / PRs / Stars)
