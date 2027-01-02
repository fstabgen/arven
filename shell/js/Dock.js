.pragma library

// Значки дока: сначала закреплённые, затем остальные запущенные. Окна одной программы — под одним значком.
function items(pinned, windows, lookup) {
    var list = [], known = Object.create(null);
    function add(entry, name) {
        var key = entry ? entry.id : name;
        if (!known[key]) {
            known[key] = { key: key, entry: entry, icon: entry ? entry.icon : name, windows: [], pinned: false, pinId: key };
            list.push(known[key]);
        }
        return known[key];
    }
    pinned.forEach(function (id) {
        var entry = lookup(id);
        if (entry) {
            var item = add(entry, id);
            item.pinned = true;
            item.pinId = id;
        }
    });
    windows.forEach(function (window) {
        var item = add(lookup(window.appId), window.appId);
        item.windows.push(window);
        if (!item.pinned) item.pinId = item.key;
    });
    return list;
}

// Заезжает ли какое-нибудь окно этого стола на место дока. Всё в долях экрана,
// area: { left, right, top }, док прижат к нижнему краю.
function covered(windows, space, area) {
    return windows.some(function (view) {
        return view.space === space && view.y + view.h > area.top
            && view.x < area.right && view.x + view.w > area.left;
    });
}

// Переставляет закреплённую программу: после after ставит за целью, иначе перед ней.
// Возвращает новый список, исходный не меняет.
function reorder(pinned, key, target, after) {
    var list = pinned.slice();
    var from = list.indexOf(key), at = list.indexOf(target);
    if (from < 0 || at < 0 || key === target) return list;
    list.splice(from, 1);
    at = list.indexOf(target);
    list.splice(at + (after ? 1 : 0), 0, key);
    return list;
}

// Закрепить или открепить программу. Ключ — тот, что лежит в panel.pinned.
function togglePin(pinned, item) {
    var key = item.pinId || item.key;
    var list = pinned.slice();
    var at = list.indexOf(key);
    if (at >= 0) list.splice(at, 1);
    else list.push(key);
    return list;
}

// Подсказка при наведении: название программы и заголовки её окон.
function tooltip(item) {
    var entry = item.entry || null;
    var heading = entry ? (entry.name || entry.id || item.key) : item.key;
    var seen = [];
    (item.windows || []).forEach(function (window) {
        var title = String(window.title || "").trim();
        if (title && seen.indexOf(title) < 0) seen.push(title);
    });
    return { heading: heading, details: seen.slice(0, 3).join("\n") };
}

// Ближайший закреплённый значок к курсору: куда встанет перетаскиваемый.
// знaчки — { pinned, pinId, x, width }, x — курсор в координатах ряда.
function nearest(items, x) {
    var best = null;
    for (var i = 0; i < items.length; i++) {
        var item = items[i];
        if (!item.pinned) continue;
        var center = item.x + item.width / 2;
        var distance = Math.abs(x - center);
        if (!best || distance < best.distance)
            best = { key: item.pinId, after: x > center, distance: distance, x: item.x, width: item.width };
    }
    if (!best) return null;
    delete best.distance;
    return best;
}
