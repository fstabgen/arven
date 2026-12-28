.pragma library

// Значки дока: сначала закреплённые, затем остальные запущенные. Окна одной программы — под одним значком.
function items(pinned, windows, lookup) {
    var list = [], known = Object.create(null);
    function add(entry, name) {
        var key = entry ? entry.id : name;
        if (!known[key]) {
            known[key] = { key: key, entry: entry, icon: entry ? entry.icon : name, windows: [] };
            list.push(known[key]);
        }
        return known[key];
    }
    pinned.forEach(function (id) { var entry = lookup(id); if (entry) add(entry, id); });
    windows.forEach(function (window) { add(lookup(window.appId), window.appId).windows.push(window); });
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
