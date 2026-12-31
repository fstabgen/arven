"""зеркала Arch: кандидаты по географии, отклик, замер скорости.

близкое по карте зеркало не обязательно быстрое, поэтому география только отбирает кандидатов,
а первыми ставятся те, что быстрее всего отдают данные.
"""
import json
import math
import os
import re
import subprocess
import urllib.request
from concurrent.futures import ThreadPoolExecutor

STATUS_URL = "https://archlinux.org/mirrors/status/json/"
ZONE_TAB = "/usr/share/zoneinfo/zone1970.tab"
PATH = "$repo/os/$arch"
# (страна, адрес): проверяются всегда и выручают, когда список с archlinux.org не скачался
SPARE = (("", "https://geo.mirror.pkgbuild.com/" + PATH),
         ("", "https://fastly.mirror.pkgbuild.com/" + PATH),
         ("RU", "https://mirror.yandex.ru/archlinux/" + PATH),
         ("RU", "https://mirror.truenetwork.ru/archlinux/" + PATH),
         ("RU", "https://mirror.nw-sys.ru/archlinux/" + PATH))
PER_COUNTRY = 3                 # чтобы одна страна не заняла весь отбор
NEARBY = 14                     # сколько кандидатов по географии опрашиваем
MEASURED = 7                    # у скольких из ответивших меряем скорость
PING_SECONDS = 6
SPEED_SECONDS = 8


def coordinates(text):
    """«+4310+13156» из zone1970.tab → (широта, долгота) в градусах."""
    found = re.match(r"([+-]\d+)([+-]\d+)$", text)
    if not found:
        return None

    def degrees(part, whole):
        sign, digits = (-1 if part[0] == "-" else 1), part[1:]
        value = int(digits[:whole]) + int(digits[whole:whole+2] or 0) / 60 + int(digits[whole+2:] or 0) / 3600
        return sign * value

    return degrees(found.group(1), 2), degrees(found.group(2), 3)


def zones(text):
    """из zone1970.tab: {пояс: (страны, точка)}."""
    found = {}
    for line in text.splitlines():
        parts = line.split("\t")
        if line.startswith("#") or len(parts) < 3:
            continue
        point = coordinates(parts[1])
        if point:
            found[parts[2]] = (parts[0].split(","), point)
    return found


def read_zones(path=ZONE_TAB):
    try:
        with open(path, encoding="utf-8") as file:
            return zones(file.read())
    except OSError:
        return {}


def distance(a, b):
    """километры по поверхности земли."""
    (lat1, lon1), (lat2, lon2) = [(math.radians(x), math.radians(y)) for x, y in (a, b)]
    half = math.sin((lat2-lat1)/2)**2 + math.cos(lat1)*math.cos(lat2)*math.sin((lon2-lon1)/2)**2
    return 12742 * math.asin(math.sqrt(half))


def listing(data):
    """[(страна, адрес, оценка)] из ответа archlinux.org: только живые и свежие https."""
    found = []
    for mirror in data.get("urls") or []:
        url, score = mirror.get("url") or "", mirror.get("score")
        if mirror.get("protocol") != "https" or not mirror.get("active", True) or score is None:
            continue
        if (mirror.get("completion_pct") or 0) < .95 or (mirror.get("delay") or 0) > 86400:
            continue
        if url.startswith("https://") and not re.search(r"[\s\"'`\\$]", url):
            found.append((mirror.get("country_code") or "", url.rstrip("/") + "/" + PATH, score))
    return found


def load(timeout=12):
    """список всех зеркал. без сети или при странном ответе — только запасные."""
    try:
        with urllib.request.urlopen(STATUS_URL, timeout=timeout) as reply:
            found = listing(json.load(reply))
    except Exception:           # noqa: BLE001 — без списка есть запасные
        found = []
    return found or [(country, url, 0) for country, url in SPARE]


def nearest(mirrors, zone, table):
    """зеркала по удалённости от пояса: сначала своя страна, дальше по карте; внутри — по оценке."""
    own, here = table.get(zone, ([], None))
    far = {}
    for countries, point in table.values():
        for country in countries:
            gap = 0 if country in own else distance(here, point) if here else 1
            far[country] = min(gap, far.get(country, gap))
    return sorted(mirrors, key=lambda m: (far.get(m[0], 1e9), m[2], m[1]))


def candidates(mirrors, zone, table, extra=()):
    taken, chosen = {}, []
    for country, url, _ in nearest(mirrors, zone, table):
        if country and taken.get(country, 0) < PER_COUNTRY and len(chosen) < NEARBY:
            taken[country] = taken.get(country, 0) + 1
            chosen.append(url)
    return list(dict.fromkeys(chosen + [url for _, url in SPARE] + list(extra)))


def probe(server, seconds):
    """(отклик в секундах, байт в секунду) при скачивании extra.db; None, если зеркало не отвечает.

    время на поиск адреса и соединение в скорость не входит: медленный DNS не портит замер.
    """
    url = server.replace("$repo", "extra").replace("$arch", os.uname().machine) + "/extra.db"
    command = ["curl", "-sfL", "-o", "/dev/null", "-m", str(seconds),
               "-w", "%{http_code} %{size_download} %{time_total} %{time_starttransfer}", url]
    try:
        # по таймауту curl выходит с ошибкой, но замеренное всё равно печатает
        out = subprocess.run(command, capture_output=True, text=True, timeout=seconds + 5,
                             env=dict(os.environ, LC_ALL="C.UTF-8")).stdout.split()
        code, size, total, first = out[0], float(out[1]), float(out[2]), float(out[3])
    except (OSError, subprocess.SubprocessError, IndexError, ValueError):
        return None
    if code != "200" or size <= 0:
        return None
    return first, size / max(total - first, .001)


def name(server):
    return server.split("/")[2] if "//" in server else server


def rank(servers, log, check=lambda: None, measure=probe):
    """три самых быстрых из списка; пусто, если не отвечает никто.

    check вызывается между замерами и бросает исключение, если установку прервали.
    """
    check()
    log("зеркала: опрашиваю %d" % len(servers))
    with ThreadPoolExecutor(max_workers=8) as pool:
        replies = list(pool.map(lambda server: measure(server, PING_SECONDS), servers))
    alive = sorted((reply[0], server) for server, reply in zip(servers, replies) if reply)
    found = []
    for _, server in alive[:MEASURED]:
        check()
        reply = measure(server, SPEED_SECONDS)
        if reply:
            log("зеркало %s: %.1f МБ/с" % (name(server), reply[1] / 1e6))
            found.append((reply[1], server))
    ranked = [server for _, server in sorted(found, key=lambda item: -item[0])]
    return (ranked or [server for _, server in alive])[:3]


def search(mirrors, query):
    """зеркала, в стране или адресе которых есть запрос."""
    query = query.strip().lower()
    return [m for m in mirrors if not query or query == m[0].lower() or len(query) > 2 and query in name(m[1]).lower()
            or len(query) <= 2 and name(m[1]).lower().endswith("." + query)]


def custom(text):
    """адрес, набранный руками, в виде строки для mirrorlist; None, если это не адрес."""
    text = text.strip().rstrip("/")
    if not re.match(r"https?://[\w.-]+(:\d+)?(/[\w.\-/$]*)?$", text):
        return None
    return text if "$repo" in text else text + "/" + PATH


def prepend(text, servers):
    """ставит servers в начало mirrorlist, остальное остаётся запасным."""
    return "".join("Server = %s\n" % server for server in servers) + text
