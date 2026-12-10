# YMuraTube

Клиент YouTube Music для iOS 5.1 и новее (`armv7` + `arm64`).

## Сборка на macOS (нативный Theos)

```bash
export THEOS=$HOME/theos
make package ipa                  # отладочная сборка с журналом
make package ipa FINALPACKAGE=1   # релизная сборка без журнала
python3 tools/check-macho.py packages/ru.ymuratube.app_*.ipa
```

Готовые `.deb` и `.ipa` появляются в `packages/`.

## Автор

- murordev
- Telegram: [@murordev](https://t.me/murordev)
- GitHub: [murordev](https://github.com/murordev)

## Лицензия

GNU General Public License v3.0 — см. [LICENSE](LICENSE).
