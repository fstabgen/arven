"""город → часовой пояс для простой установки. в консоли флешки набрать можно только латиницу."""
import json
import urllib.parse
import urllib.request

from . import accounts

URL = "https://geocoding-api.open-meteo.com/v1/search?count=5&language=ru&name="


def parse(data):
    """[(подпись, часовой пояс)] из ответа сервиса; пояса, которых нет в системе, пропускаем."""
    found = []
    for place in data.get("results") or []:
        zone = place.get("timezone")
        if not zone or not accounts.known_zone(zone):
            continue
        names = (place.get("name"), place.get("admin1"), place.get("country"))
        found.append((", ".join(dict.fromkeys(name for name in names if name)), zone))
    return found


def find(query, timeout=8):
    """то же по названию города. без сети или при странном ответе — пустой список."""
    try:
        with urllib.request.urlopen(URL + urllib.parse.quote(query), timeout=timeout) as reply:
            return parse(json.load(reply))
    except Exception:           # noqa: BLE001 — поиск не обязателен, есть список поясов
        return []
