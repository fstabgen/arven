.pragma library
// Геометрия экранов: разбор wlr-randr, прилипание при перетаскивании, сохранение.

var SCALES = [1, 1.25, 1.5, 1.75, 2]

function parse(text) {
    return JSON.parse(text).map(function (output) {
        var modes = output.modes || []
        var current = modes.filter(function (m) { return m.current })[0]
            || modes.filter(function (m) { return m.preferred })[0] || modes[0]
            || { width: 1920, height: 1080, refresh: 60 }
        return {
            name: output.name,
            title: [output.make, output.model].filter(function (s) { return s && s !== "Unknown" }).join(" ") || output.name,
            enabled: output.enabled !== false,
            modes: modes,
            width: current.width, height: current.height, refresh: current.refresh,
            scale: output.scale || 1,
            transform: output.transform || "normal",
            x: output.position ? output.position.x : 0,
            y: output.position ? output.position.y : 0
        }
    })
}

// размер на общем рабочем пространстве: с учётом масштаба и поворота
function size(screen) {
    var w = Math.round(screen.width / screen.scale), h = Math.round(screen.height / screen.scale)
    return /90|270/.test(screen.transform) ? { w: h, h: w } : { w: w, h: h }
}

// «1920x1080» без повторов, от большего к меньшему
function resolutions(screen) {
    var seen = []
    screen.modes.slice().sort(function (a, b) { return b.width * b.height - a.width * a.height })
        .forEach(function (m) {
            var key = m.width + "x" + m.height
            if (seen.indexOf(key) < 0) seen.push(key)
        })
    return seen
}

function rates(screen, width, height) {
    var seen = []
    screen.modes.filter(function (m) { return m.width === width && m.height === height })
        .map(function (m) { return m.refresh })
        .sort(function (a, b) { return b - a })
        .forEach(function (r) {
            if (!seen.length || Math.round(seen[seen.length - 1]) !== Math.round(r)) seen.push(r)
        })
    return seen
}

// брошенный экран прилипает к ближайшей стороне соседа и не налезает на него
function snap(screens, index, x, y) {
    var me = size(screens[index]), best = null
    screens.forEach(function (other, i) {
        if (i === index || !other.enabled) return
        var o = size(other)
        // вдоль стороны: не дальше касания, края и центр притягиваются
        function along(value, start, length, own) {
            var marks = [start, start + length - own, start + Math.round((length - own) / 2)]
            for (var k = 0; k < marks.length; k++)
                if (Math.abs(value - marks[k]) < Math.min(length, own) * 0.12) return marks[k]
            return Math.max(start - own + 1, Math.min(start + length - 1, value))
        }
        var spots = [
            { x: other.x - me.w, y: along(y, other.y, o.h, me.h) },
            { x: other.x + o.w, y: along(y, other.y, o.h, me.h) },
            { x: along(x, other.x, o.w, me.w), y: other.y - me.h },
            { x: along(x, other.x, o.w, me.w), y: other.y + o.h }
        ]
        spots.forEach(function (spot) {
            var clash = screens.some(function (s, j) {
                if (j === index || !s.enabled) return false
                var b = size(s)
                return spot.x < s.x + b.w && spot.x + me.w > s.x && spot.y < s.y + b.h && spot.y + me.h > s.y
            })
            var far = Math.pow(spot.x - x, 2) + Math.pow(spot.y - y, 2)
            if (!clash && (!best || far < best.far)) best = { x: spot.x, y: spot.y, far: far }
        })
    })
    return best ? { x: best.x, y: best.y } : { x: 0, y: 0 }
}

// то, что уходит в settings.json; левый верхний угол всегда в нуле
function store(screens, previous) {
    var on = screens.filter(function (s) { return s.enabled })
    var left = Math.min.apply(null, on.map(function (s) { return s.x }))
    var top = Math.min.apply(null, on.map(function (s) { return s.y }))
    var names = screens.map(function (s) { return s.name })
    // настройки отключённых сейчас мониторов не теряем
    return (previous || []).filter(function (p) { return names.indexOf(p.name) < 0 }).concat(screens.map(function (s) {
        if (!s.enabled) return { name: s.name, mode: "off" }
        return {
            name: s.name,
            mode: s.width + "x" + s.height + "@" + Math.round(s.refresh * 1000),
            x: s.x - left, y: s.y - top, scale: s.scale, transform: s.transform
        }
    }))
}

// как вернуть всё назад, если новый режим не показал картинку
function revert(screens) { return store(screens, []) }
