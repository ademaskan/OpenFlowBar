# OpenFlowBar

[![CI](https://github.com/ademaskan/OpenFlowBar/actions/workflows/ci.yml/badge.svg)](https://github.com/ademaskan/OpenFlowBar/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/ademaskan/OpenFlowBar)](https://github.com/ademaskan/OpenFlowBar/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

An independent, lightweight native macOS menu bar controller for **1MORE SonoFlow** and compatible Bluetooth headphones — built in pure Swift & SwiftUI (Universal Binary for Apple Silicon & Intel, zero Electron, zero accounts, zero vendor servers).

> **Disclaimer:** OpenFlowBar is an **unofficial**, independent open-source project and is **not affiliated with, endorsed by, or sponsored by 1MORE Inc.** "1MORE", "SonoFlow", and related product names are trademarks of their respective owners and are used solely to identify hardware compatibility. See [NOTICE.md](NOTICE.md) for details.

<p align="center">
  <img src="docs/screenshot.png" alt="OpenFlowBar macOS menu bar app — Presets & 10-Band Custom EQ" width="760">
</p>

---

## Features

- **Live Menu Bar Status:** Displays battery percentage and active listening mode (`ANC`, `Transparency`, `Off`) right in the macOS menu bar with 3 display styles (*Icon + Mode + Battery*, *Icon + Battery*, or *Icon Only*).
- **Noise Control & Multi-Model Support:** One-click **ANC On / Transparency / Off** switching, plus automatic support for model-specific controls when connected to compatible hardware (*Adaptive / Strong / Mild / Wind* ANC strength, *Low-Latency Game Mode*, *Spatial Audio*).
- **12 Studio-Grade EQ Presets + 10-Band Custom EQ:** Instant switching across all 12 built-in presets, plus an interactive 10-band vertical graphic EQ (`-3 dB` to `+3 dB`) written directly to headphone DSP with local saved profiles (*Gaming*, *Movies*, *Music*, etc.).
- **Audio Volume & Output Switcher:** Built-in volume slider and one-click *Headphones ↔ Mac Speakers* output toggle.
- **Smart HFP / A2DP Profile Monitor:** Detects when macOS drops Bluetooth audio into **16 kHz mono HFP (microphone) mode** — which locks ANC switching in firmware — identifies the macOS app holding the microphone (e.g. *Steam*, *Discord*), and offers a one-click switch to the built-in Mac microphone.
- **Global Keyboard Shortcut (`⌥⌘A`):** Cycle listening modes from any app or game without requiring macOS Accessibility permissions.
- **Battery & Mode Alerts:** Native macOS notifications for low/critical battery (`≤20%` / `≤10%`) and physical earcup ANC button presses.
- **Dual-Device Connection Toggle:** View and toggle Dual-Device mode with a built-in restart confirmation guard.
- **7 Languages Built-In:** English, Türkçe, Deutsch, Español, Français, 简体中文, and 日本語 — follows macOS language or switches live in-app.
- **Optional Update Check & Privacy First:** Never contacts 1MORE servers, collects zero telemetry, and never touches the firmware OTA channel. Manual **Updates** button checks GitHub Releases only when clicked.

## Supported Models

| Model | Model Code | Battery & FW | ANC / Transparency | EQ Presets | 10-Band Custom EQ | Extra Controls | Status |
| --- | --- | :---: | :---: | :---: | :---: | --- | --- |
| **1MORE SonoFlow** | `HC905` | ✅ | ✅ | ✅ | ✅ | Dual Device | Tested (`v1.3.0`) |
| **1MORE SonoFlow SE** | `HC306` | ✅ | ✅ | ✅ | ✅ | Dual Device | Auto-detected |
| **1MORE SonoFlow S / QC30** | `HC905S` / `QC30` | ✅ | ✅ | ✅ | ✅ | Dual Device, Game Mode, Spatial Audio | Auto-detected |
| **1MORE Aero / EVO** | `ES903` / `EH902` | ✅ | ✅ (4 strengths) | ✅ | ✅ | Dual Device, Spatial Audio (Aero) | Auto-detected |
| **1MORE AERO Q32 / Q50 / ComfoBuds Pro** | `Q32` / `Q50` / `ES901` | ✅ | ✅ | ✅ | — | Model-dependent | Auto-detected |

*If you test OpenFlowBar on another model, feel free to open an issue or PR with your feedback!*

## Requirements

- macOS 14.0 (Sonoma) or later (Apple Silicon `arm64` & Intel `x86_64`)
- Bluetooth-paired compatible headphones

## Installation

### Option 1: Download Universal Release
1. Download `OpenFlowBar-v1.1.0-macos-universal.zip` from the [Releases](../../releases) page.
2. Unzip and move `OpenFlowBar.app` into `/Applications`.
3. Because the release is ad-hoc signed (no paid Apple Developer ID), macOS Gatekeeper may ask for confirmation on first launch:
   - Right-click `OpenFlowBar.app` → **Open**, or run:
     ```bash
     xattr -dr com.apple.quarantine /Applications/OpenFlowBar.app
     ```
4. Grant **Bluetooth** permission when macOS prompts.

### Option 2: Build from Source
Requires Swift 5.9+ (Xcode Command Line Tools are sufficient; full Xcode is not required):

```bash
git clone https://github.com/ademaskan/OpenFlowBar.git
cd OpenFlowBar
swift test
./Scripts/install.sh
open /Applications/OpenFlowBar.app
```

To build a Universal Binary (`arm64` + `x86_64`) archive locally:

```bash
./Scripts/release_zip.sh
```

## Localization

OpenFlowBar ships with 7 built-in localizations under `Sources/OpenFlowBar/Resources/*.lproj/Localizable.strings`:

| Code | Language |
| --- | --- |
| `en` | English |
| `tr` | Türkçe |
| `de` | Deutsch |
| `es` | Español |
| `fr` | Français |
| `zh-Hans` | 简体中文 |
| `ja` | 日本語 |

Contributions for additional languages are very welcome!

## License

Released under the [MIT License](LICENSE). See [NOTICE.md](NOTICE.md) for interoperability and trademark information.
