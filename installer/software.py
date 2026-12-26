"""Список программ для установщика: название, откуда, пакеты, пояснение."""
from collections import namedtuple

Soft = namedtuple("Soft", "cat name source packages about default builtin")
CATEGORIES = ("Браузеры", "Общение", "Игры", "Медиа", "Графика", "Офис", "Код", "VPN", "Система")
HAPP_URL = "https://github.com/Happ-proxy/happ-desktop/releases/latest/download/Happ.linux.x64.pkg.tar.zst"


def _s(cat, name, packages, about, source="pacman", default=False, builtin=False):
    return Soft(cat, name, source, tuple(packages.split()), about, default or builtin, builtin)


SOFTWARE = (
    _s("Браузеры", "Firefox", "firefox", "Уже входит в Arven", builtin=True),
    _s("Браузеры", "Chromium", "chromium", "Основа Chrome без служб Google"),
    _s("Браузеры", "Vivaldi", "vivaldi", "Браузер с массой настроек"),
    _s("Браузеры", "Brave", "brave-bin", "Chromium со встроенной блокировкой рекламы", "aur"),
    _s("Браузеры", "Zen", "zen-browser-bin", "Firefox с боковыми вкладками", "aur"),

    _s("Общение", "Telegram", "telegram-desktop", "Официальный клиент"),
    _s("Общение", "AyuGram", "ayugram-desktop-bin", "Telegram с режимом призрака", "aur"),
    _s("Общение", "Kotatogram", "kotatogram-desktop-bin", "Лёгкий форк Telegram", "aur"),
    _s("Общение", "Discord", "com.discordapp.Discord", "Официальный клиент", "flatpak"),
    _s("Общение", "Vesktop", "vesktop-bin", "Discord с Vencord, нормальный захват экрана", "aur"),
    _s("Общение", "Signal", "signal-desktop", "Защищённый мессенджер"),
    _s("Общение", "ZapZap", "zapzap", "Клиент WhatsApp", "aur"),
    _s("Общение", "Thunderbird", "thunderbird", "Почта"),

    _s("Игры", "Steam", "steam", "Включит репозиторий multilib"),
    _s("Игры", "Prism Launcher", "prismlauncher", "Minecraft: сборки и моды"),
    _s("Игры", "Sober (Roblox)", "org.vinegarhq.Sober", "Запуск Roblox", "flatpak"),
    _s("Игры", "Lutris", "lutris", "Игры из разных магазинов и установщиков"),
    _s("Игры", "Heroic", "heroic-games-launcher-bin", "Epic Games и GOG", "aur"),
    _s("Игры", "Yume Nikki", "yume-nikki", "Сюрреалистичная инди-игра", "aur"),
    _s("Игры", "MangoHud", "mangohud", "FPS и нагрузка поверх игры"),
    _s("Игры", "GameMode", "gamemode", "Режим производительности на время игры"),

    _s("Медиа", "mpv", "mpv", "Лёгкий видеоплеер", default=True),
    _s("Медиа", "imv", "imv", "Просмотр картинок", default=True),
    _s("Медиа", "VLC", "vlc vlc-plugins-all", "Плеер, открывающий всё"),
    _s("Медиа", "Spotify", "com.spotify.Client", "Музыкальный стриминг", "flatpak"),
    _s("Медиа", "Amberol", "amberol", "Плеер для локальной музыки"),
    _s("Медиа", "Яндекс Музыка", "yandex-music", "Клиент Яндекс Музыки", "aur"),

    _s("Графика", "GIMP", "gimp", "Редактор картинок"),
    _s("Графика", "Krita", "krita", "Рисование"),
    _s("Графика", "Inkscape", "inkscape", "Векторная графика"),
    _s("Графика", "Blender", "blender", "3D-моделирование и анимация"),
    _s("Графика", "Kdenlive", "kdenlive", "Видеомонтаж"),
    _s("Графика", "OBS Studio", "obs-studio", "Запись экрана и стримы"),
    _s("Графика", "Audacity", "audacity", "Редактор звука"),

    _s("Офис", "LibreOffice", "libreoffice-fresh libreoffice-fresh-ru", "Документы и таблицы, с русским языком"),
    _s("Офис", "OnlyOffice", "onlyoffice-bin", "Офис, похожий на Microsoft", "aur"),
    _s("Офис", "Obsidian", "obsidian", "Заметки в Markdown"),
    _s("Офис", "Zathura", "zathura zathura-pdf-mupdf", "Лёгкий просмотр PDF", default=True),

    _s("Код", "Neovim", "neovim", "Редактор в терминале"),
    _s("Код", "VS Code", "code", "Открытая сборка Code - OSS"),
    _s("Код", "VS Codium", "vscodium-bin", "VS Code без телеметрии", "aur"),
    _s("Код", "Zed", "zed", "Быстрый редактор на Rust"),
    _s("Код", "Node.js", "nodejs npm", "JavaScript и npm"),
    _s("Код", "Python pip", "python-pip", "Установка пакетов Python"),
    _s("Код", "Rust", "rustup", "Компилятор через rustup"),
    _s("Код", "Godot", "godot", "Игровой движок"),
    _s("Код", "Git и GitHub CLI", "git github-cli", "git и команда gh"),
    _s("Код", "lazygit", "lazygit", "git в терминале с меню"),
    _s("Код", "Docker", "docker docker-compose", "Контейнеры"),

    _s("VPN", "Happ", HAPP_URL, "VLESS, VMess, Trojan по подпискам", "github"),
    _s("VPN", "JustRay", "justray", "TUI-клиент на Xray", "aur"),
    _s("VPN", "WireGuard", "wireguard-tools", "Утилиты WireGuard"),

    _s("Система", "Thunar", "thunar gvfs thunar-archive-plugin", "Файловый менеджер", default=True),
    _s("Система", "Архиватор", "file-roller unzip 7zip", "zip, 7z и другие", default=True),
    _s("Система", "btop", "btop", "Монитор процессов", default=True),
    _s("Система", "fastfetch", "fastfetch", "Сведения о системе"),
    _s("Система", "GParted", "gparted", "Разделы дисков с графикой"),
    _s("Система", "Timeshift", "timeshift", "Снимки системы для отката"),
    _s("Система", "KeePassXC", "keepassxc", "Менеджер паролей"),
    _s("Система", "Bluetooth", "bluez bluez-utils blueman", "Служба и окно настройки"),
    _s("Система", "Микшер громкости", "pavucontrol", "Громкость по приложениям"),
    _s("Система", "qBittorrent", "qbittorrent", "Торрент-клиент"),
    _s("Система", "Transmission", "transmission-gtk", "Совсем простой торрент-клиент"),
)

AUR_HELPERS = (
    ("yay", "yay-bin", "Самый популярный, по нему больше всего гайдов."),
    ("paru", "paru-bin", "Написан на Rust, перед сборкой показывает PKGBUILD."),
)


def defaults():
    return {soft.name for soft in SOFTWARE if soft.default}


def by_source(chosen):
    """{источник: [пакеты]} для выбранных названий; встроенное уже стоит."""
    result = {}
    for soft in SOFTWARE:
        if soft.name in chosen and not soft.builtin:
            result.setdefault(soft.source, []).extend(soft.packages)
    return result
