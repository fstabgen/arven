"""что можно поставить как рабочий стол: окружения, оконные менеджеры и готовые оболочки."""
from collections import namedtuple

Desktop = namedtuple("Desktop", "kind name about details url packages aur login wms")
KINDS = (("de", "окружения (DE)"), ("wm", "оконные менеджеры"), ("shell", "готовые оболочки"))


def _d(kind, name, about, details, url, packages="", login="greetd", aur="", wms=()):
    return Desktop(kind, name, about, details, url, tuple(packages.split()), tuple(aur.split()), login, wms)


DESKTOPS = (
    _d("de", "Arven Desktop", "фирменный лёгкий рабочий стол",
       "плавающие окна, простые анимации, панель, «пуск» и свои настройки. основан на Wayfire.",
       "github.com/fstabgen/arven", "greetd-tuigreet"),
    _d("de", "GNOME", "простой и понятный, но тяжёлый",
       "мало настраивается из коробки, зато всё согласовано между собой.", "gnome.org", "gnome gdm", "gdm"),
    _d("de", "KDE Plasma", "похож на Windows, гибко настраивается",
       "панель, меню и окна меняются как угодно. тяжелее лёгких столов.", "kde.org/plasma-desktop",
       "plasma-meta konsole dolphin sddm", "sddm"),
    _d("de", "Cinnamon", "привычный вид в духе Windows 7",
       "удобный классический стол, ресурсы потребляет умеренно.", "github.com/linuxmint/cinnamon",
       "cinnamon gnome-terminal lightdm lightdm-gtk-greeter", "lightdm"),
    _d("de", "XFCE", "классический и очень лёгкий",
       "проверенный временем стол для слабых компьютеров.", "xfce.org",
       "xfce4 xfce4-goodies lightdm lightdm-gtk-greeter", "lightdm"),
    _d("de", "LXQt", "минималистичный на Qt",
       "небольшой классический стол без лишнего.", "lxqt-project.org", "lxqt breeze-icons sddm", "sddm"),

    _d("wm", "Hyprland", "тайлинг: окна выстраиваются сеткой",
       "анимации и много настроек, конфигурируется текстовыми файлами.", "hypr.land", "hyprland kitty"),
    _d("wm", "Niri", "окна идут лентой по порядку",
       "новые окна встают справа и не меняют размер соседних.", "github.com/niri-wm/niri",
       "niri alacritty fuzzel"),
    _d("wm", "Mango", "гибкая логика расположения окон",
       "лёгкий композитор на основе dwl с несколькими раскладками.", "github.com/mangowm/mango",
       "mangowm foot"),

    _d("shell", "serpantinum", "оболочка для Hyprland",
       "у неё свой интерактивный установщик: он запустится после первого входа.",
       "github.com/ilyamiro/serpantinum", "hyprland kitty git", wms=("Hyprland",)),
    _d("shell", "Noctalia", "спокойная оболочка без визуального шума",
       "панель, уведомления и настройки. работает с несколькими оконными менеджерами.",
       "github.com/noctalia-dev/noctalia", "noctalia", wms=("Hyprland", "Niri", "Mango")),
    _d("shell", "Caelestia", "яркая оболочка в стиле Material You",
       "плавные анимации и цвета под обои. заметно тяжелее остальных.", "github.com/caelestia-dots/shell",
       "hyprland kitty", aur="caelestia-shell", wms=("Hyprland",)),
)


def find(name):
    return next(item for item in DESKTOPS if item.name == name)


def of_kind(kind):
    return [item for item in DESKTOPS if item.kind == kind]


def packages(name, wm=None):
    """(из репозиториев, из AUR). браузер ставится с любым столом."""
    item = find(name)
    repo = list(item.packages)
    login = item.login
    if wm and item.kind == "shell":
        repo += [p for p in find(wm).packages if p not in repo]
    if login == "greetd":
        repo += ["greetd"] + ([] if "greetd-tuigreet" in repo else ["greetd-tuigreet"])
    return repo + ["firefox"], list(item.aur)
