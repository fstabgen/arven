"""ответы прошлой попытки, чтобы не вводить всё заново. разметка дисков запоминается только на время смены ветки.

лежит в /tmp live-системы, то есть в памяти: после перезагрузки пропадает. пароли
хранятся только хешами.
"""
import json
import os
import subprocess

from . import accounts
from . import desktops
from . import software as sw


class Hashed(str):
    """уже зашифрованный пароль: chpasswd получает его с ключом -e."""


def hash_password(password):
    if isinstance(password, Hashed):
        return password
    result = subprocess.run(["openssl", "passwd", "-6", "-stdin"], input=password + "\n",
                            capture_output=True, text=True, check=True)
    return Hashed(result.stdout.strip())


def save(path, answers):
    try:
        data = dict(answers, software=sorted(answers["software"]),
                    passwords={key: hash_password(value) for key, value in answers["passwords"].items()})
        os.makedirs(os.path.dirname(path), exist_ok=True)
        flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW
        with open(os.open(path, flags, 0o600), "w", encoding="utf-8") as file:
            json.dump(data, file, ensure_ascii=False)
    except (OSError, subprocess.CalledProcessError):
        pass                                    # без кэша просто спросим всё ещё раз


def load(path):
    """ответы или None, если кэша нет или он не подходит к этой версии установщика."""
    try:
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
        item = desktops.find(data["desktop"])
        if accounts.check_user(data["user"]) or accounts.check_host(data["host"]) \
                or data["timezone"] not in accounts.timezones() \
                or (data["wm"] is not None and data["wm"] not in item.wms) \
                or data["aur"] not in [name for name, _, _ in sw.AUR_HELPERS]:
            return None
        data["passwords"] = {key: Hashed(data["passwords"][key]) for key in ("root", "user")}
        data["software"] = {soft.name for soft in sw.SOFTWARE if soft.name in data["software"]}
        return data
    except (OSError, ValueError, KeyError, TypeError, StopIteration):
        return None


def keep_disks(path, disks, before):
    """план разметки для установщика другой ветки."""
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as file:
            json.dump({"disks": disks, "before": before}, file)
    except (OSError, TypeError):
        pass                                    # тогда диски разметят заново


def kept_disks(path, before):
    """план разметки, если диски с тех пор не изменились. читается один раз."""
    try:
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
        forget(path)
        return data["disks"] if data["before"] == json.loads(json.dumps(before)) else None
    except (OSError, ValueError, KeyError, TypeError):
        return None


def forget(path):
    try:
        os.remove(path)
    except OSError:
        pass
