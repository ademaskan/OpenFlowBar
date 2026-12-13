# OpenFlowBar

[![CI](https://github.com/ademaskan/OpenFlowBar/actions/workflows/ci.yml/badge.svg)](https://github.com/ademaskan/OpenFlowBar/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/ademaskan/OpenFlowBar)](https://github.com/ademaskan/OpenFlowBar/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

An independent, lightweight macOS menu bar controller for **1MORE SonoFlow** Bluetooth headphones (built in native Swift / SwiftUI, no Electron, no background daemons, no accounts, 100% offline).

> **Disclaimer:** OpenFlowBar is an **unofficial**, independent open-source project and is **not affiliated with, endorsed by, or sponsored by 1MORE Inc.** "1MORE" and "SonoFlow" are trademarks of their respective owners and are used solely to describe hardware compatibility. See [NOTICE.md](NOTICE.md) for details.

---

## Features

- **Live Menu Bar Status:** Displays battery percentage and active listening mode (`ANC`, `Transparency`, `Off`) directly in the macOS menu bar with customizable display styles (*Icon + Mode + Battery*, *Icon + Battery*, or *Icon Only*).
- **Noise Control Switching:** One-click switching between **ANC On**, **Transparency**, and **Off** over Bluetooth SPP (RFCOMM).
- **12 Studio-Grade EQ Presets:** Instant switching across all 12 built-in presets (*Studio, Bass Reducer, Bass Booster, Acoustic, Classical, Podcast, Deep, Electronic, Hip-Hop, Lounge, Pop, Voice*).
- **10-Band Custom EQ Editor & Saved Profiles:** Interactive vertical 10-band graphic EQ (`100 Hz – 14.5 kHz`, `-3 dB` to `+3 dB`) written directly to the headphone DSP, plus local saved profiles (*Gaming*, *Movies*, *Music*, etc.).
- **Dual-Device Toggle:** View and toggle Dual-Device connection mode (with a confirmation guard, since toggling restarts the headphones).
- **HFP / A2DP Audio Profile Monitor:** Detects when macOS drops Bluetooth audio into **16 kHz mono HFP (microphone) mode** — which locks ANC switching in headphone firmware — and provides a one-click switch back to the MacBook built-in microphone.
- **7 Languages Built-In:** English, Türkçe, Deutsch, Español, Français, 简体中文, and 日本語 — follows macOS system language automatically or can be switched live in-app.
- **100% Local & Safe:** Zero network requests, zero telemetry, and never touches the firmware OTA channel.

## Supported Hardware

| Model | Firmware Tested | Battery | ANC / Transparency | 12 EQ Presets | 10-Band Custom EQ | Dual Device |
| --- | --- | :---: | :---: | :---: | :---: | :---: |
| **1MORE SonoFlow (HC905)** | `1.3.0` | ✅ | ✅ | ✅ | ✅ | ✅ |

*Other 1MORE Bluetooth headphones sharing the standard SPP control channel (e.g., SonoFlow SE / HC306) may also work; feel free to open an issue with your experience.*

> **Note on HFP / Microphone Mode:** While macOS or an app (such as a game, Discord, or Steam Voice) actively uses the headphone microphone, the SonoFlow switches to 16 kHz mono HFP mode and its firmware temporarily locks ANC changes. OpenFlowBar detects this automatically and lets you switch input to your Mac's built-in microphone.

## Requirements

- macOS 14.0 (Sonoma) or later
- Bluetooth-paired compatible headphones

## Installation

### Option 1: Download Prebuilt Release
1. Download `OpenFlowBar-v1.0.0-macos-arm64.zip` from the [Releases](../../releases) page.
2. Unzip and move `OpenFlowBar.app` into `/Applications`.
3. Because the release is ad-hoc signed (no paid Apple Developer ID), macOS Gatekeeper may ask for confirmation on first launch:
   - Right-click `OpenFlowBar.app` → **Open**, or run:
     ```bash
     xattr -dr com.apple.quarantine /Applications/OpenFlowBar.app
     ```
4. Grant **Bluetooth** permission when macOS prompts so OpenFlowBar can read and control your headphones.

### Option 2: Build from Source
Requires Swift 5.9+ (Xcode Command Line Tools are sufficient; full Xcode is not required):

```bash
git clone https://github.com/ademaskan/OpenFlowBar.git
cd OpenFlowBar
swift test
./Scripts/install.sh
open /Applications/OpenFlowBar.app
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
