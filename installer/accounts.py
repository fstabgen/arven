"""имя пользователя, пароли, имя компьютера и часовые пояса."""
import re
from pathlib import Path

RESERVED = {"root", "bin", "daemon", "mail", "ftp", "http", "nobody", "dbus", "git", "greeter", "sddm", "gdm"}
ZONEINFO = Path("/usr/share/zoneinfo")


def check_user(name):
    """None, если имя годится, иначе что не так."""
    if not re.fullmatch(r"[a-z_][a-z0-9_-]{0,31}", name):
        return "имя: строчные латинские буквы, цифры, _ и -, не с цифры"
    if name in RESERVED or name.startswith("systemd-"):
        return "имя %s занято системой" % name
    return None


def check_host(name):
    if not re.fullmatch(r"[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?", name):
        return "имя компьютера: латинские буквы, цифры и -, не по краям"
    return None


def check_password(password):
    if not password:
        return "пароль не может быть пустым"
    # в консоли входа русская раскладка недоступна
    if not password.isascii():
        return "только латиница, цифры и знаки: проверьте раскладку"
    return None


def timezones(root=ZONEINFO):
    for name in ("zone1970.tab", "zone.tab"):
        try:
            lines = (root / name).read_text(encoding="utf-8").splitlines()
        except OSError:
            continue
        zones = [line.split("\t")[2] for line in lines if line and not line.startswith("#")]
        if zones:
            return sorted(zones) + ["UTC"]
    return ["UTC"]


def known_zone(name, root=ZONEINFO):
    """пояс есть в системе. в общем списке нет некоторых имён, например Europe/Amsterdam."""
    if not re.fullmatch(r"[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+){0,2}", name):
        return False
    return name == "UTC" or (root / name).is_file()


def search(zones, query):
    query = query.strip().lower().replace(" ", "_")
    return [zone for zone in zones if query in zone.lower()]
