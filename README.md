# Arven

Лёгкий десктоп на Arch Linux: Wayfire, плавающие окна, простые анимации. Ранняя версия.

## Установка

```bash
sudo pacman -S --needed - < packages.txt
```

## Запуск

Из свободного TTY (не изнутри Hyprland):

```bash
./bin/arven-session
```

Настройки: **Win+I**. Выход: **Ctrl+Alt+Backspace**.

## Устройство

| Путь | Что это |
|---|---|
| `bin/arven-session` | запуск сессии |
| `bin/arven-apply` | собирает `wayfire.ini` из настроек |
| `bin/arven-wallpaper` | обои |
| `settings-ui/` | окно настроек (Quickshell) |
| `defaults/settings.json` | настройки по умолчанию |
| `wallpapers/` | свои обои, нарисованы для Arven |

Твои настройки лежат в `~/.config/arven/settings.json`.

## Клавиши

Win+1…9 стол, Win+Shift+1…9 перенести окно, Win+Q терминал, Win+D лаунчер,
Win+F браузер, Win+C закрыть, Win+P весь экран, Win+←/→/↑/↓ прилипание, Alt+Tab окна.
