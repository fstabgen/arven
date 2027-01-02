.pragma library

// Разбор /proc/stat и /proc/meminfo для виджета загрузки в панели.
function parseStat(text) {
    var out = { total: 0, idle: 0, totalMem: 0, availMem: 0 }
    var lines = String(text || "").trim().split(/\r?\n/)
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim()
        if (line.indexOf("cpu ") === 0) {
            var parts = line.split(/\s+/).slice(1).map(Number)
            out.total = parts.reduce(function (a, b) { return a + b }, 0)
            out.idle = (parts[3] || 0) + (parts[4] || 0)
        } else if (line.indexOf("MemTotal:") === 0) {
            out.totalMem = Number(line.split(/\s+/)[1]) || 0
        } else if (line.indexOf("MemAvailable:") === 0) {
            out.availMem = Number(line.split(/\s+/)[1]) || 0
        }
    }
    return out
}

// загрузка процессора в процентах между двумя замерами
function cpu(prev, cur) {
    if (!prev || !cur) return 0
    var dt = cur.total - prev.total, di = cur.idle - prev.idle
    if (!(dt > 0)) return 0
    return Math.max(0, Math.min(100, Math.round(100 * (1 - di / dt))))
}

// занятая память в процентах
function memory(stat) {
    if (!stat || !(stat.totalMem > 0)) return 0
    return Math.max(0, Math.min(100, Math.round(100 * (stat.totalMem - stat.availMem) / stat.totalMem)))
}
