# YMuraTube

A native YouTube Music client designed for iOS 5.1 and newer (`armv7` + `arm64`).

## Features

- Modern YouTube Music interface tailored for legacy iOS devices
- Home, Explore, and Library tabs with personal recommendations and playlists
- Audio playback engine with background audio support and lock screen controls
- Now Playing screen with queue management, lyrics, and related tracks
- Dual language interface support (English / Russian)
- Native build supporting both 32-bit (`armv7`) and 64-bit (`arm64`) architectures

## Building from Source

The project builds with native Theos on macOS:

```bash
export THEOS=$HOME/theos

# Debug build with logging
make package ipa

# Release build
make package ipa FINALPACKAGE=1

# Validate Mach-O binary architectures and minimum OS requirements
python3 tools/check-macho.py packages/ru.ymuratube.app_*.ipa
```

Output `.deb` and `.ipa` packages will be placed in the `packages/` directory.

## Author

- Telegram: [@murordev](https://t.me/murordev)

## License

This project is licensed under the GNU General Public License v3.0 — see the [LICENSE](LICENSE) file for details.
