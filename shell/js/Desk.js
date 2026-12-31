.pragma library

// Значки рабочего стола. Элемент: { id, col, row } или папка { folder, apps: [id], col, row }.
// Все функции возвращают новый список и не меняют старый.
var DEFAULTS = ["firefox", "arven-settings", "arven-update"]

function copy(items) { return JSON.parse(JSON.stringify(items)) }

function taken(items, col, row, skip) {
    return items.findIndex((item, i) => i !== skip && item.col === col && item.row === row)
}

// ближайшая свободная клетка; если всё занято, возвращает саму цель
function nearest(items, col, row, cols, rows, skip) {
    let best = null, score = Infinity
    for (let c = 0; c < cols; c++)
        for (let r = 0; r < rows; r++) {
            const d = (c - col) * (c - col) + (r - row) * (r - row)
            if (d < score && taken(items, c, r, skip) < 0) { best = { col: c, row: r }; score = d }
        }
    return best || { col: col, row: row }
}

function clamp(value, size) { return Math.max(0, Math.min(size - 1, value || 0)) }

// раскладка под этот экран: всё внутри сетки и без наложений
function fit(items, cols, rows) {
    const done = []
    for (const item of copy(items))
        done.push(Object.assign(item, nearest(done, clamp(item.col, cols), clamp(item.row, rows), cols, rows, -1)))
    return done
}

function defaults(rows) {
    return DEFAULTS.map((id, i) => ({ id: id, col: Math.floor(i / rows), row: i % rows }))
}

// есть ли программа на столе или в папке
function find(items, id) {
    return items.findIndex(item => item.id === id || (item.apps || []).includes(id))
}

// бросили значок в клетку: на программу — получится папка, на папку — ляжет в неё
function drop(items, from, col, row, cols, rows, title) {
    const next = copy(items), moved = next[from]
    if (!moved) return next
    col = clamp(col, cols)
    row = clamp(row, rows)
    const at = taken(next, col, row, from)
    if (at >= 0 && moved.id !== undefined) {
        const target = next[at]
        if (target.apps) target.apps.push(moved.id)
        else next[at] = { folder: title || "Папка", apps: [target.id, moved.id], col: col, row: row }
        next.splice(from, 1)
        return next
    }
    Object.assign(moved, nearest(next, col, row, cols, rows, from))
    return next
}

// новая программа (из «Пуска»); уже лежащую на столе просто переносим
function add(items, id, col, row, cols, rows) {
    const next = copy(items), there = find(next, id)
    if (there >= 0)
        return next[there].id === id && col !== undefined ? drop(next, there, col, row, cols, rows) : next
    if (col === undefined) {
        let free = null
        for (let c = 0; c < cols && !free; c++)
            for (let r = 0; r < rows && !free; r++)
                if (taken(next, c, r, -1) < 0) free = { col: c, row: r }
        col = free ? free.col : cols - 1
        row = free ? free.row : rows - 1
    }
    col = clamp(col, cols)
    row = clamp(row, rows)
    const at = taken(next, col, row, -1)
    if (at >= 0) {
        next.push({ id: id, col: col, row: row })
        return drop(next, next.length - 1, col, row, cols, rows)
    }
    next.push({ id: id, col: col, row: row })
    return next
}

// убрать программу из папки; из одной программы папка не получается
function removeFromFolder(items, index, id) {
    const next = copy(items), folder = next[index]
    if (!folder || !folder.apps) return next
    folder.apps = folder.apps.filter(app => app !== id)
    if (folder.apps.length === 1) next[index] = { id: folder.apps[0], col: folder.col, row: folder.row }
    else if (!folder.apps.length) next.splice(index, 1)
    return next
}

function takeOut(items, index, id, col, row, cols, rows) {
    const next = removeFromFolder(items, index, id)
    const cell = nearest(next, clamp(col, cols), clamp(row, rows), cols, rows, -1)
    next.push({ id: id, col: cell.col, row: cell.row })
    return next
}

function dissolve(items, index, cols, rows) {
    const next = copy(items), folder = next[index]
    if (!folder || !folder.apps) return next
    next.splice(index, 1)
    for (const id of folder.apps) {
        const cell = nearest(next, folder.col, folder.row, cols, rows, -1)
        next.push({ id: id, col: cell.col, row: cell.row })
    }
    return next
}

// по столбцам сверху вниз, без дыр
function tidy(items, rows) {
    return copy(items).sort((a, b) => a.col - b.col || a.row - b.row)
        .map((item, i) => Object.assign(item, { col: Math.floor(i / rows), row: i % rows }))
}
