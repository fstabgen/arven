"""список программ для установщика: название, откуда, пакеты, пояснение."""
from collections import namedtuple

Soft = namedtuple("Soft", "cat name source packages about default builtin details")
CATEGORIES = ("браузеры", "общение", "игры", "медиа", "графика", "офис", "код", "VPN", "система")
HAPP_URL = "https://github.com/Happ-proxy/happ-desktop/releases/latest/download/Happ.linux.x64.pkg.tar.zst"


DETAILS = {
    "Firefox":
        "независимый браузер с открытым кодом и упором на приватность. хорошо работает в Wayland и поддерживает полноценные блокировщики рекламы.",
    "Chromium":
        "открытая основа Chrome без служб Google. открывает все современные сайты, но памяти ест немало.",
    "Vivaldi":
        "браузер для любителей настраивать всё под себя: расположение вкладок, панели, горячие клавиши, заметки.",
    "Brave":
        "Chromium с блокировщиком рекламы и трекеров из коробки.",
    "Zen":
        "браузер на движке Firefox с вертикальными вкладками и спокойным интерфейсом.",
    "Telegram":
        "быстрый и привычный официальный клиент со всеми обычными функциями.",
    "AyuGram":
        "Telegram с режимом призрака и возможностью видеть удалённые и изменённые сообщения. это сторонний клиент: пользуетесь на свой риск.",
    "Kotatogram":
        "форк Telegram с компактными списками чатов и тонкой настройкой вида.",
    "Discord":
        "официальный клиент в изолированном Flatpak со всеми библиотеками внутри.",
    "Vesktop":
        "Discord на базе Vencord. нормально захватывает экран со звуком в Wayland и уже содержит плагины.",
    "Signal":
        "мессенджер со сквозным шифрованием по умолчанию. для тех, кому важна приватность переписки и звонков.",
    "ZapZap":
        "отдельное приложение для WhatsApp на Qt вместо вкладки в браузере.",
    "Thunderbird":
        "почтовый клиент с календарём и несколькими ящиками.",
    "Steam":
        "главный игровой магазин. Proton запускает многие игры для Windows. потребуется репозиторий multilib.",
    "Minecraft (PolyMC)":
        "открытый лаунчер Minecraft: несколько версий игры рядом, установка модов и сборок.",
    "Sober (Roblox)":
        "запускает Android-версию Roblox на Linux в изолированном окружении.",
    "Lutris":
        "собирает игры из разных магазинов в одном месте и ставит их по готовым сценариям.",
    "Heroic":
        "открытый клиент для библиотек Epic Games, GOG и Amazon.",
    "Yume Nikki":
        "бесплатная классика на RPG Maker 2003: героиня бродит по странным мирам своих снов. английская версия.",
    "MangoHud":
        "показывает поверх игры FPS, загрузку и температуры.",
    "GameMode":
        "переключает систему в режим производительности, пока игра запущена.",
    "mpv":
        "видеоплеер почти без интерфейса: быстрый, открывает практически всё, управляется с клавиатуры.",
    "imv":
        "маленький просмотрщик картинок для Wayland.",
    "VLC":
        "привычный плеер, открывающий файлы, диски и сетевые потоки.",
    "Spotify":
        "крупный музыкальный стриминг. в россии недоступен: приходится менять регион примерно раз в две недели.",
    "Amberol":
        "простой и красивый плеер для музыки, лежащей на диске. без эквалайзера и радио.",
    "Яндекс Музыка":
        "официальное приложение сервиса. пакет из AUR поддерживает сторонний человек.",
    "GIMP":
        "редактор растровой графики: слои, ретушь, обои и аватарки.",
    "Krita":
        "программа для рисования, особенно удобна с планшетом.",
    "Inkscape":
        "векторный редактор для логотипов и значков.",
    "Blender":
        "3D: моделирование, анимация, рендер. требователен к видеокарте и памяти.",
    "Kdenlive":
        "видеомонтаж с дорожками и эффектами.",
    "OBS Studio":
        "запись экрана и трансляции.",
    "Audacity":
        "запись и редактирование звука.",
    "LibreOffice":
        "полный офисный пакет: документы, таблицы, презентации. с русским языком.",
    "OnlyOffice":
        "офис с интерфейсом, похожим на Microsoft Office, и хорошей совместимостью с его файлами.",
    "Obsidian":
        "заметки в обычных файлах Markdown со связями между ними.",
    "Zathura":
        "минималистичный просмотр PDF с управлением с клавиатуры.",
    "Neovim":
        "редактор в терминале, расширяется плагинами на Lua.",
    "VS Code":
        "популярный редактор для веба и конфигов. это открытая сборка Code - OSS из репозиториев Arch.",
    "VS Codium":
        "тот же VS Code, собранный из открытых исходников без телеметрии.",
    "Zed":
        "лёгкий и быстрый редактор на Rust.",
    "Node.js":
        "среда для JavaScript вне браузера вместе с менеджером пакетов npm.",
    "Python pip":
        "установщик библиотек Python. ставьте их в виртуальное окружение.",
    "Rust":
        "ставит rustup. после установки выполните: rustup default stable.",
    "Godot":
        "открытый движок для 2D и 3D игр.",
    "Git и GitHub CLI":
        "система версий git и команда gh для работы с GitHub из терминала.",
    "lazygit":
        "коммиты, ветки и история в терминале без заучивания команд.",
    "Docker":
        "контейнеры для разработки и серверов.",
    "Happ":
        "клиент прокси с импортом подписок по ссылке или QR-коду. ставится из релиза на GitHub.",
    "JustRay":
        "лёгкий клиент прокси в терминале: VLESS, VMess, Trojan, WireGuard и другие, подписки.",
    "WireGuard":
        "утилиты wg и wg-quick для своих VPN-конфигов.",
    "Nautilus":
        "файловый менеджер из GNOME. без него или Thunar файлы придётся смотреть только в терминале.",
    "Thunar":
        "простой и быстрый файловый менеджер, легче Nautilus.",
    "архиватор":
        "открывает и создаёт архивы zip, 7z, tar.",
    "btop":
        "наглядный монитор процессора, памяти, дисков и сети.",
    "fastfetch":
        "показывает сведения о системе и логотип в терминале.",
    "GParted":
        "графический редактор разделов дисков.",
    "Timeshift":
        "снимки системы, чтобы откатиться после неудачного обновления.",
    "KeePassXC":
        "пароли в зашифрованном файле на вашем компьютере.",
    "Bluetooth":
        "служба Bluetooth и окно Blueman для наушников и мышей.",
    "микшер громкости":
        "pavucontrol: громкость по приложениям и выбор устройства вывода.",
    "qBittorrent":
        "торрент-клиент со встроенным поиском.",
    "Transmission":
        "торрент-клиент без лишних настроек.",
}


def _s(cat, name, packages, about, source="pacman", default=False, builtin=False):
    return Soft(cat, name, source, tuple(packages.split()), about, default or builtin, builtin, DETAILS[name])


SOFTWARE = (
    _s("браузеры", "Firefox", "firefox", "ставится вместе с системой", builtin=True),
    _s("браузеры", "Chromium", "chromium", "основа Chrome без служб Google"),
    _s("браузеры", "Vivaldi", "vivaldi", "браузер с массой настроек"),
    _s("браузеры", "Brave", "brave-bin", "Chromium со встроенной блокировкой рекламы", "aur"),
    _s("браузеры", "Zen", "zen-browser-bin", "Firefox с боковыми вкладками", "aur"),

    _s("общение", "Telegram", "telegram-desktop webkitgtk-6.0", "официальный клиент"),
    _s("общение", "AyuGram", "ayugram-desktop-bin webkitgtk-6.0", "Telegram с режимом призрака", "aur"),
    _s("общение", "Kotatogram", "kotatogram-desktop-bin", "лёгкий форк Telegram", "aur"),
    _s("общение", "Discord", "com.discordapp.Discord", "официальный клиент", "flatpak"),
    _s("общение", "Vesktop", "vesktop-bin", "Discord с Vencord, нормальный захват экрана", "aur"),
    _s("общение", "Signal", "signal-desktop", "защищённый мессенджер"),
    _s("общение", "ZapZap", "zapzap", "клиент WhatsApp", "aur"),
    _s("общение", "Thunderbird", "thunderbird", "почта"),

    _s("игры", "Steam", "steam", "включит репозиторий multilib"),
    _s("игры", "Minecraft (PolyMC)", "org.polymc.PolyMC", "лаунчер Minecraft", "flatpak"),
    _s("игры", "Sober (Roblox)", "org.vinegarhq.Sober", "запуск Roblox", "flatpak"),
    _s("игры", "Lutris", "lutris", "игры из разных магазинов и установщиков"),
    _s("игры", "Heroic", "heroic-games-launcher-bin", "Epic Games и GOG", "aur"),
    _s("игры", "Yume Nikki", "yumenikki-en", "сюрреалистичная инди-игра", "aur"),
    _s("игры", "MangoHud", "mangohud", "FPS и нагрузка поверх игры"),
    _s("игры", "GameMode", "gamemode", "режим производительности на время игры"),

    _s("медиа", "mpv", "mpv", "лёгкий видеоплеер", default=True),
    _s("медиа", "imv", "imv", "просмотр картинок", default=True),
    _s("медиа", "VLC", "vlc vlc-plugins-all", "плеер, открывающий всё"),
    _s("медиа", "Spotify", "com.spotify.Client", "музыкальный стриминг", "flatpak"),
    _s("медиа", "Amberol", "amberol", "плеер для локальной музыки"),
    _s("медиа", "Яндекс Музыка", "yandex-music", "официальное приложение Яндекс Музыки", "aur"),

    _s("графика", "GIMP", "gimp", "редактор картинок"),
    _s("графика", "Krita", "krita", "рисование"),
    _s("графика", "Inkscape", "inkscape", "векторная графика"),
    _s("графика", "Blender", "blender", "3D-моделирование и анимация"),
    _s("графика", "Kdenlive", "kdenlive", "видеомонтаж"),
    _s("графика", "OBS Studio", "obs-studio", "запись экрана и стримы"),
    _s("графика", "Audacity", "audacity", "редактор звука"),

    _s("офис", "LibreOffice", "libreoffice-fresh libreoffice-fresh-ru", "документы и таблицы, с русским языком"),
    _s("офис", "OnlyOffice", "onlyoffice-bin", "офис, похожий на Microsoft", "aur"),
    _s("офис", "Obsidian", "obsidian", "заметки в Markdown"),
    _s("офис", "Zathura", "zathura zathura-pdf-mupdf", "лёгкий просмотр PDF", default=True),

    _s("код", "Neovim", "neovim", "редактор в терминале"),
    _s("код", "VS Code", "code", "открытая сборка Code - OSS"),
    _s("код", "VS Codium", "vscodium-bin", "VS Code без телеметрии", "aur"),
    _s("код", "Zed", "zed", "быстрый редактор на Rust"),
    _s("код", "Node.js", "nodejs npm", "JavaScript и npm"),
    _s("код", "Python pip", "python-pip", "установка пакетов Python"),
    _s("код", "Rust", "rustup", "компилятор через rustup"),
    _s("код", "Godot", "godot", "игровой движок"),
    _s("код", "Git и GitHub CLI", "git github-cli", "git и команда gh"),
    _s("код", "lazygit", "lazygit", "git в терминале с меню"),
    _s("код", "Docker", "docker docker-compose", "контейнеры"),

    _s("VPN", "Happ", HAPP_URL, "VLESS, VMess, Trojan по подпискам", "github"),
    _s("VPN", "JustRay", "justray-bin", "VPN-клиент в терминале", "aur"),
    _s("VPN", "WireGuard", "wireguard-tools", "утилиты WireGuard"),

    _s("система", "Nautilus", "nautilus gvfs", "файловый менеджер", default=True),
    _s("система", "Thunar", "thunar gvfs thunar-archive-plugin", "файловый менеджер полегче"),
    _s("система", "архиватор", "file-roller unzip 7zip", "zip, 7z и другие", default=True),
    _s("система", "btop", "btop", "монитор процессов", default=True),
    _s("система", "fastfetch", "fastfetch", "сведения о системе"),
    _s("система", "GParted", "gparted", "разделы дисков с графикой"),
    _s("система", "Timeshift", "timeshift", "снимки системы для отката"),
    _s("система", "KeePassXC", "keepassxc", "менеджер паролей"),
    _s("система", "Bluetooth", "bluez bluez-utils blueman", "служба и окно настройки"),
    _s("система", "микшер громкости", "pavucontrol", "громкость по приложениям"),
    _s("система", "qBittorrent", "qbittorrent", "торрент-клиент"),
    _s("система", "Transmission", "transmission-gtk", "совсем простой торрент-клиент"),
)

AUR_HELPERS = (
    ("yay", "yay-bin", "самый популярный, больше гайдов"),
    ("paru", "paru-bin", "на Rust, показывает PKGBUILD"),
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
