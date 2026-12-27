.pragma library
// Плитки «Пуска»: раскладка по сетке, перетаскивание и группы. Порядок в списке = порядок на экране.

function size(tile) {
    if (tile.type === "matrix") return [2, 1];
    return ["clock", "weather", "system", "calendar"].indexOf(tile.type) >= 0 ? [2, 2] : [1, 1];
}

// Каждая плитка встаёт на первое свободное место.
function pack(tiles, columns) {
    var used = {}, places = [], rows = 0;
    function free(x, y, w, h) {
        for (var i = x; i < x + w; i++)
            for (var j = y; j < y + h; j++)
                if (used[i + ":" + j]) return false;
        return true;
    }
    tiles.forEach(function (tile) {
        var s = size(tile), w = s[0], h = s[1];
        for (var y = 0; ; y++) {
            for (var x = 0; x + w <= columns; x++) {
                if (!free(x, y, w, h)) continue;
                for (var i = x; i < x + w; i++)
                    for (var j = y; j < y + h; j++) used[i + ":" + j] = true;
                places.push({ x: x, y: y, w: w, h: h });
                rows = Math.max(rows, y + h);
                return;
            }
        }
    });
    return { places: places, rows: rows };
}

function copy(tiles) { return JSON.parse(JSON.stringify(tiles)); }

function apps(tile) {
    return tile.type === "app" ? [tile.id] : tile.type === "group" ? tile.items.slice() : null;
}

// Плитку from бросили в точку (cx, cy), координаты в клетках.
// Программа на середине программы или группы объединяется с ней, иначе меняется порядок.
function drop(tiles, from, cx, cy, columns) {
    var next = copy(tiles), places = pack(tiles, columns).places, to = -1;
    for (var i = 0; i < places.length; i++) {
        var p = places[i];
        if (i !== from && cx >= p.x && cx < p.x + p.w && cy >= p.y && cy < p.y + p.h) to = i;
    }
    if (to < 0) {
        var p0 = places[from];
        if (cx >= p0.x && cx < p0.x + p0.w && cy >= p0.y && cy < p0.y + p0.h) return next;
        next.push(next.splice(from, 1)[0]);   // бросили в пустое место: в конец
        return next;
    }
    var target = places[to];
    var centre = Math.abs(cx - target.x - target.w / 2) < 0.3 && Math.abs(cy - target.y - target.h / 2) < 0.3;
    var moving = apps(next[from]), staying = apps(next[to]);
    if (centre && moving && staying) {
        moving.forEach(function (id) { if (staying.indexOf(id) < 0) staying.push(id); });
        next[to] = { type: "group", name: next[to].name || "Группа", items: staying };
        next.splice(from, 1);
        return next;
    }
    next.splice(to, 0, next.splice(from, 1)[0]);
    return next;
}

function remove(tiles, index) {
    var next = copy(tiles);
    next.splice(index, 1);
    return next;
}

function ungroup(tiles, index) {
    var next = copy(tiles);
    var items = next[index].items.map(function (id) { return { type: "app", id: id }; });
    next.splice.apply(next, [index, 1].concat(items));
    return next;
}
