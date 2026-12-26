# Arven

Лёгкий десктоп на Arch Linux: Wayfire, плавающие окна, простые анимации. Ранняя версия.

## Установка и обновление

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/fstabgen/arven/first-stage/bin/arven-update)
```

Клонирует репозиторий в `~/.cache/arven`, ставит Arven в `~/.local/share/arven`, доставляет недостающие пакеты и собирает конфиг. Систему не обновляет.

## Запуск

Из свободного TTY (не изнутри Hyprland):

```bash
~/.local/share/arven/bin/arven-session
```

Настройки: **Win+I**. Выход: **Ctrl+Alt+Backspace**.

## Устройство

| Путь | Что это |
|---|---|
| `bin/arven-session` | запуск сессии |
| `bin/arven-apply` | собирает `wayfire.ini` из настроек |
| `bin/arven-wallpaper` | обои |
| `settings-ui/` | окно настроек (Quickshell) |
| `shell/` | фоновая служба: панель, лаунчер и скриншоты |
| `defaults/settings.json` | настройки по умолчанию |
| `wallpapers/` | свои обои, нарисованы для Arven |

Твои настройки лежат в `~/.config/arven/settings.json`.

## Клавиши

Win+1…9 стол, Win+Shift+1…9 перенести окно, Win+Q терминал, Win+D лаунчер,
Win+F браузер, Win+C закрыть, Win+P весь экран, Win+←/→/↑/↓ прилипание, Alt+Tab окна.

Скриншоты: Win+Shift+S область, Win+Shift+A весь экран (или PrtSc / Win+PrtSc).
Сохраняются в `~/Pictures/Screenshots`.
Свернуть окно: Win+M или щелчок по значку на панели. Средний щелчок по значку закрывает окно.
