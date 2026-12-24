<div align="center">

<img src="assets/icon.png" alt="Hub app icon" width="128" height="128">

# Hub

**A fast, customizable macOS menu bar command center for window layouts, app groups, quick actions, and display brightness.**

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-555555?logo=apple&logoColor=white)](#installation)
[![Swift 5](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)](https://developer.apple.com/xcode/swiftui/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Latest Release](https://img.shields.io/github/v/release/dwightrockwood-source/hub?label=release&color=brightgreen)](https://github.com/dwightrockwood-source/hub/releases/latest)
[![GitHub Stars](https://img.shields.io/github/stars/dwightrockwood-source/hub?style=social)](https://github.com/dwightrockwood-source/hub/stargazers)

### [⬇️ Download Hub v2.3.0 (.dmg)](https://github.com/dwightrockwood-source/hub/releases/download/v2.3.0/Hub.dmg)

<img src="assets/preview.png" alt="Hub menu bar popover and the Settings Studio with live drag-and-drop preview, window mode recorder, and top indicators" width="100%">

</div>

---

## Why Hub?

Hub lives in your menu bar and puts the things you do all day — arranging windows, opening groups of apps, quick system toggles, brightness — behind one click.

- 🪶 **100% native** — written in Swift & SwiftUI, no Electron, tiny footprint
- 🔒 **Private by design** — zero telemetry, zero tracking, zero accounts; your setup is a local JSON file
- 🎛️ **Fully yours** — every button's name, icon, color, size, position, and action can be changed
- 🔄 **Auto-updates** — Sparkle 2 keeps Hub up to date in the background
- 🆓 **Free & open source** — MIT licensed

## ✨ Feature Highlights

| | Feature | What it does |
|---|---|---|
| 🧲 | **Snap-to-Fit Grid** | Choose **1, 2, or 3 buttons per row** and drag tiles around in a live preview, just like rearranging apps on a home screen. Other buttons slide out of the way and everything snaps into place. |
| 🎥 | **Live Window Mode Recorder** | Arrange your windows once, hit **Record Current Windows**, and Hub remembers every app's exact position and size. Restore the whole layout with one click, and use **Test Layout** to try it first. |
| 🗂️ | **App Groups** | One button can open a single app or a whole group — think *School* (apps A, B, C), *Fun* (apps D, E, F), or *Open All*. |
| ⚡ | **Plug-and-Play Quick Actions** | A ready-made gallery: Dark Mode, Mute Audio, Keep Awake, Lock Screen, Sleep Display, Play/Pause, Screenshot, Clean Desk (hide other apps), Downloads/Desktop folders, Empty Trash, Apple Shortcuts, Open Link, and Window Shuffle. |
| 🎨 | **Per-Button Styling** | Pick each button's name, icon (from a categorized symbol library), and color, plus Compact / Regular / Large tile heights. Show or hide any button. |
| 🔆 | **Dual Brightness Control** | Use **real display brightness** (built-in screen, Apple displays, and external monitors with DDC/CI) or a click-through **Dark Overlay** dimmer for monitors and adapters that block hardware brightness. Or hide the slider. |
| 📊 | **Live Top Indicators** | Put a live status pill at the top of Hub: Battery, Wi-Fi, CPU & Memory, Audio Output, Keep Awake, Clock & Date, or a Network Device check that shows if another computer on your network is online. |
| 🖨️ | **Bambu Lab 3D Printer Progress Bar** | Optional live progress card inside Hub over LAN Only Mode MQTT (zero external dependencies) — shows print percentage, time remaining, layer progress, nozzle/bed temps, and a built-in **Test Connection** tool in Settings. |
| 🛡️ | **AI Auto-Allow** | A toggle button (styled like Keep Awake) that answers permission popups from AI apps such as Claude, ChatGPT, Cursor, Grok, and Gemini, including AI sites in browsers. It clicks **Always Allow**, or **Allow** when there is no Always Allow button. Before clicking, a quick local safety check reads the popup text and clicks **Deny** only when the request is clearly unsafe (deleting or wiping files, `sudo` or disabling security, passwords or secrets, purchases, destructive commands). If it cannot tell what is being asked, it leaves the popup for you. Off by default; popup text never leaves your Mac. |
| 💾 | **Export & Import Setups** | Back up or share your whole Hub layout as a JSON file, or start fresh with the Clean Starter setup. |
| 🚀 | **Launch at Login** | Optional, one toggle. |

## 📦 Installation

### Option 1 — Download (easiest)

1. Download **[Hub v2.3.0 (.dmg)](https://github.com/dwightrockwood-source/hub/releases/download/v2.3.0/Hub.dmg)**.
2. Open the DMG and drag **Hub** into **Applications**.
3. Open Hub — it appears as a grid icon in your menu bar. Click it, then open **Settings** to customize.

> **First launch note:** Hub is signed with a self-signed certificate (not an Apple Developer ID). If macOS says it can't verify the app, **right-click Hub → Open**, then click **Open** again. You only need to do this once.

### Option 2 — Build from source

Requires macOS 13+ on Apple Silicon and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/dwightrockwood-source/hub.git
cd hub && ./build.sh
```

`build.sh` downloads Sparkle automatically if needed, and signs ad-hoc unless a stable signing identity is available. The app is created at `build/Hub.app`. Use `./build.sh --install` to put it straight into `/Applications`, or `./make_dmg.sh` to package a DMG.

## 🛡️ Permissions & Privacy

- **Accessibility** — Hub asks for Accessibility permission so it can move and resize other apps' windows for Window Modes and Window Shuffle. Without it, the rest of Hub still works.
- **Screen Recording** — only needed if you use the Screenshot quick action.
- **Everything stays on your Mac.** Hub has no analytics, no tracking, and no accounts. Settings are stored locally in `~/Library/Application Support/Hub/config.json`. The only network activity is Sparkle checking GitHub for updates and the optional Network Device indicator pinging a computer on your own network.

## 🗂️ Project Layout

```
hub/
├── src/                  Swift source
│   ├── AppDelegate.swift     Menu bar item, popover, settings window, Sparkle
│   ├── Models.swift          Config model, grid sizes, starter setup
│   ├── Views.swift           The Hub popover
│   ├── SettingsViews.swift   Settings Studio, live preview, drag & drop
│   ├── WindowManager.swift   Window modes, recorder, Window Shuffle
│   ├── Brightness.swift      Display brightness + dark overlay dimmer
│   ├── QuickActions.swift    Plug-and-play quick actions
│   ├── TopIndicators.swift   Live top status indicators
│   ├── BambuPrinter.swift    Native LAN MQTT client & delta-state tracker
│   ├── AIAutoApprove*.swift  AI permission popup watcher, local safety check
│   └── NetworkDeviceCheck.swift
├── assets/               Icon and preview images
├── Info.plist
└── build.sh
```

## 🤝 Contributing

Bug reports, ideas, and pull requests are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md). If Hub is useful to you, a ⭐ helps other people find it.

## 📄 License

[MIT](LICENSE) © 2026 Dwight Rockwood
