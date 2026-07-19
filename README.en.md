<div align="center">

# Kimi Quota Widget Lite

**A native macOS tool that does one thing: shows your Kimi Code remaining quota in the menu bar and a system widget**

[![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-black?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.0-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![CI](https://github.com/yyswordsman-CN/kimi-quota-widget-lite/actions/workflows/ci.yml/badge.svg)](https://github.com/yyswordsman-CN/kimi-quota-widget-lite/actions/workflows/ci.yml)

[中文](README.md) · [How it works](docs/how-it-works.md) · [Security](SECURITY.md) · [MIT License](LICENSE)

</div>

---

How much is left in the 5-hour window? Is the weekly quota holding up? How long until reset?

Stop opening [kimi.com/code/console](https://www.kimi.com/code/console) just to check. This little tool lives in your menu bar with the remaining percentage and reset countdown always a glance away — and a desktop widget keeps the quota ring and progress bars in sight.

Derived from [codex-quota-widget-lite](https://github.com/yyswordsman-CN/codex-quota-widget-lite) (MIT), maintained as an independent project that runs alongside the Codex edition.

<!-- Screenshots: uncomment and point to real files
<div align="center">
  <img src="docs/screenshots/widget-medium-light.png" alt="Medium widget" width="360">
  <img src="docs/screenshots/widget-small-dark.png" alt="Small widget" width="170">
</div>
-->

## Features

- **Menu bar** — 5-hour window remaining % + reset countdown, auto-refreshes every 5 minutes
- **Dropdown detail** — remaining % and reset time for the 5-hour window and weekly quota, plan level, last-updated time
- **Desktop widget** — small / medium sizes, quota ring + per-window progress bars, light & dark adaptive
- **Self-maintaining credentials** — reads the CLI login credential and refreshes the access token before it expires
- **Privacy first** — no telemetry, no third-party requests, never reads conversations or project files

## Screenshots

> Placeholder — menu bar and widget screenshots to be added under `docs/screenshots/`.

## Quick start

### 1. One-time credential setup (pick one)

**Option A (recommended, zero-config): sign in with the Kimi Code CLI**

```bash
~/.kimi-code/bin/kimi login
```

Finish the device-code authorization. This tool reads the credential the CLI writes to `~/.kimi-code/credentials/kimi-code.json` and refreshes the access token automatically before it expires.

**Option B: paste an API key manually**

Menu bar icon → "Set Kimi API Key…", paste a `sk-kimi-` key generated in the Kimi Code console. The key is stored only in your macOS Keychain.

When not signed in, the menu shows "Not logged in · how to sign in"; once a credential file appears, the next refresh picks it up automatically.

### 2. Install

**Requirements**: macOS 13+, an active Kimi Code subscription (any level), Xcode and Command Line Tools

```bash
git clone https://github.com/yyswordsman-CN/kimi-quota-widget-lite.git
cd kimi-quota-widget-lite
./test.sh        # build + self-test + full checks
./install.sh     # build and install to ~/Applications
```

After install: Control-click the desktop → Edit Widgets (macOS 14+) or Notification Center (macOS 13), search **Kimi Quota Lite**. Keep "Launch at Login" enabled. The app lives only in the menu bar and shows no Dock icon.

### PKG installer (for distribution)

```bash
./scripts/build-installer.sh   # outputs .build/installer/Kimi-Quota-Lite-1.0.0.pkg
```

> A non-notarized PKG is for personal / small-scale testing only. Friction-free public distribution requires a Developer ID Installer signature and notarization.

## Uninstall

```bash
./uninstall.sh                 # keep the cached snapshot
./uninstall.sh --purge-data    # also remove the cached quota snapshot
```

## Privacy boundaries

The app only reads the credential file produced by your own CLI login (or the API key you paste into the Keychain), and only makes read-only quota requests to `auth.kimi.com` and `api.kimi.com`.

- Does not read conversations, session files, or project files
- Requests no Accessibility / Screen Recording permission
- No telemetry, no update downloads, no third-party requests

See [How it works](docs/how-it-works.md) and [Security](SECURITY.md) for details.

## Known limitation

`https://api.kimi.com/coding/v1/usages` is an undocumented endpoint used by the Kimi CLI itself. Its fields or User-Agent gating may change without notice; parsing is deliberately tolerant, but an upstream change may require an update.

## License

[MIT](LICENSE) © 2026 yyswordsman-CN
