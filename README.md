<div align="center">

<img src="https://raw.githubusercontent.com/murordev/YMuraTube/main/Resources/AppIcons/AppIcon60x60%402x.png" width="100" height="100" alt="YMuraTube Icon" style="border-radius: 22px;" />

# YMuraTube

**A modern, lightweight native YouTube Music client tailored for legacy iOS devices.**

[![iOS](https://img.shields.io/badge/iOS-5.1%20%2B-000000.svg?style=flat-square&logo=apple&logoColor=white)](https://apple.com)
[![Architecture](https://img.shields.io/badge/Arch-armv7%20%7C%20arm64-critical.svg?style=flat-square)](https://github.com/murordev/YMuraTube)
[![License](https://img.shields.io/badge/License-GPLv3-blue.svg?style=flat-square)](LICENSE)
[![Telegram](https://img.shields.io/badge/Telegram-@murordev-2CA5E0.svg?style=flat-square&logo=telegram&logoColor=white)](https://t.me/murordev)

<br/>

Designed from scratch with Objective-C and Theos to bring the full modern YouTube Music experience to vintage iPhones and iPads without compromise.

</div>

---

## ✨ Features

- 🎧 **Authentic Modern UI** — True-to-life 3-tab layout: **Home**, **Explore**, and **Library** with Speed Dial shortcuts, personalized mixes, and mood categories.
- 📱 **Now Playing & Mini-Player** — Smooth interactive player with artwork gestures, queue management, lyrics, and related tracks.
- 🔊 **Uninterrupted Background Playback** — Native audio session handling with lock screen controls, Remote Control events, and background continuation even during long pauses.
- ⚡ **Full Architecture Support** — Universal fat binary covering both 32-bit legacy devices (`armv7`, iOS 5.1+) and modern 64-bit hardware (`arm64`).
- 🌐 **Dual Localization** — Complete support for both **English** and **Russian** interface languages with custom native dialogs.
- 🔐 **Persistent Web Session** — Secure Google account login with seamless cookie preservation across reboots and reinstalls.

---

## 🛠️ Building from Source

### Prerequisites

- macOS with [Theos](https://theos.dev) installed
- iOS SDK (`iPhoneOS9.3.sdk` or suitable legacy SDK configured in Theos)

### Compilation

```bash
# Set your Theos environment path
export THEOS=$HOME/theos

# Build debug package (.deb and .ipa) with verbose logging
make package ipa

# Build production release package
make package ipa FINALPACKAGE=1
```

### Binary Verification

Validate Mach-O slice compatibility and minimal deployment target:

```bash
python3 tools/check-macho.py packages/ru.ymuratube.app_*.ipa
```

The resulting packages will be available in the `packages/` directory.

---

## 📲 Compatibility

| Architecture | Minimum iOS | Tested Devices |
| :---: | :---: | :---: |
| **armv7** (32-bit) | iOS 5.1 | iPhone 3GS, iPhone 4, iPhone 4S, iPhone 5, iPhone 5C, iPad 1–4, iPod touch 4–5 |
| **arm64** (64-bit) | iOS 7.0 | iPhone 5S up to iPhone 7, iPad Air, iPad mini 2+ |

---

## 📬 Contact & Support

For questions, suggestions, or bug reports, feel free to reach out:

[![Telegram Contact](https://img.shields.io/badge/Chat-Telegram-2CA5E0?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/murordev)

---

## 📄 License

This project is open-source and distributed under the terms of the **GNU General Public License v3.0**. See the [LICENSE](LICENSE) file for more information.
