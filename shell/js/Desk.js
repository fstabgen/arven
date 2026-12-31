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

// ---- несколько значков сразу ----

// убрать значки с номерами picked
function remove(items, picked) {
    return copy(items).filter((item, i) => !picked.includes(i))
}

// все picked — программы: складываем их в значок at (папка из него получится сама)
function gather(items, picked, at, title) {
    const next = copy(items), target = next[at]
    const ids = picked.map(i => next[i].id)
    if (target.apps) target.apps = target.apps.concat(ids)
    else next[at] = { folder: title || "Папка", apps: [target.id].concat(ids), col: target.col, row: target.row }
    return next.filter((item, i) => !picked.includes(i))
}

// сдвинуть группу, не ломая её форму и не выходя за край
function shift(items, picked, dc, dr, cols, rows) {
    const next = copy(items)
    if (!picked.length) return next
    const across = picked.map(i => next[i].col), down = picked.map(i => next[i].row)
    dc = Math.max(-Math.min(...across), Math.min(cols - 1 - Math.max(...across), dc))
    dr = Math.max(-Math.min(...down), Math.min(rows - 1 - Math.max(...down), dr))
    const placed = next.filter((item, i) => !picked.includes(i))
    const late = []
    for (const i of picked) {
        const want = { col: next[i].col + dc, row: next[i].row + dr }
        if (taken(placed, want.col, want.row, -1) < 0) placed.push(Object.assign(next[i], want))
        else late.push([i, want])
    }
    // кому место занято, встают рядом
    for (const [i, want] of late) placed.push(Object.assign(next[i], nearest(placed, want.col, want.row, cols, rows, -1)))
    return next
}

// перетащили: anchor — значок, за который тянули, col и row — где он оказался
function move(items, picked, anchor, col, row, cols, rows, title) {
    col = clamp(col, cols)
    row = clamp(row, rows)
    const at = taken(items, col, row, -1)
    if (at >= 0 && !picked.includes(at) && picked.every(i => items[i].id !== undefined))
        return gather(items, picked, at, title)
    return shift(items, picked, col - items[anchor].col, row - items[anchor].row, cols, rows)
}

// «Вставить»: левый верхний из вырезанных встаёт в клетку
function paste(items, picked, col, row, cols, rows) {
    if (!picked.length) return copy(items)
    const first = picked.slice().sort((a, b) => items[a].col - items[b].col || items[a].row - items[b].row)[0]
    return shift(items, picked, clamp(col, cols) - items[first].col, clamp(row, rows) - items[first].row, cols, rows)
}

function group(items, picked, title) {
    const apps = picked.filter(i => items[i].id !== undefined)
    return apps.length < 2 ? copy(items) : gather(items, apps.slice(1), apps[0], title)
}

// «Новая папка», «Новая папка (2)» и так далее
function freshName(items, base) {
    let name = base
    for (let n = 2; items.some(item => item.folder === name); n++) name = base + " (" + n + ")"
    return name
}

function newFolder(items, col, row, cols, rows, title) {
    const next = copy(items)
    const cell = nearest(next, clamp(col, cols), clamp(row, rows), cols, rows, -1)
    next.push({ folder: freshName(next, title), apps: [], col: cell.col, row: cell.row })
    return next
}

// какие значки задела рамка
function inRect(items, x1, y1, x2, y2, cellW, cellH, above) {
    const left = Math.min(x1, x2), right = Math.max(x1, x2), top = Math.min(y1, y2), bottom = Math.max(y1, y2)
    const found = []
    items.forEach((item, i) => {
        const x = 12 + item.col * cellW, y = above + item.row * cellH
        if (left < x + cellW - 10 && right > x + 10 && top < y + cellH - 10 && bottom > y + 10) found.push(i)
    })
    return found
}

// по имени или по типу (сначала папки); labels — подписи в том же порядке, что items
function sort(items, labels, byType, rows) {
    return items.map((item, i) => [copy([item])[0], String(labels[i])])
        .sort((a, b) => (byType ? (b[0].apps ? 1 : 0) - (a[0].apps ? 1 : 0) : 0) || a[1].localeCompare(b[1]))
        .map((pair, i) => Object.assign(pair[0], { col: Math.floor(i / rows), row: i % rows }))
}

// стрелки: ближайший значок в ту сторону
function step(items, from, dx, dy) {
    const here = items[from]
    let best = from, score = Infinity
    items.forEach((item, i) => {
        const ahead = (item.col - here.col) * dx + (item.row - here.row) * dy
        const aside = Math.abs((item.col - here.col) * dy) + Math.abs((item.row - here.row) * dx)
        if (ahead > 0 && ahead + aside * 3 < score) { best = i; score = ahead + aside * 3 }
    })
    return best
}

// Ключи значков между перестановками, чтобы те же самые значки переезжали, а не рисовались заново.
// Программа — это её id; папка узнаётся по общим программам или по клетке.
function match(previous, items, serial) {
    const used = {}
    const folders = previous.filter(old => old.item.apps)
    const keys = items.map(item => item.id !== undefined ? item.id : null)
    const claim = (same) => items.forEach((item, i) => {
        if (keys[i] !== null) return
        const old = folders.find(old => !used[old.key] && same(old.item, item))
        if (old) { keys[i] = old.key; used[old.key] = true }
    })
    claim((old, item) => old.apps.some(app => item.apps.includes(app)))
    claim((old, item) => old.col === item.col && old.row === item.row)
    return { keys: keys.map(key => key !== null ? key : "folder:" + (++serial)), serial: serial }
}
