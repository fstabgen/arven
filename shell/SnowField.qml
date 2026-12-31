import QtQuick

// Снег на обоях: падает и ложится сугробом внизу экрана. Мышью смахивается; с зажатой
// кнопкой скатывается в снежок, два снежка рядом становятся снеговиком.
// Мышь берёт только там, где лежит снег: остальное достаётся тому, что под ним.
Item {
    id: field
    property real floorY: height
    property bool snowmen: true
    property bool running: true
    property color scarf: "#E5734F"
    property var hit: []                // где лежит снег: [{ x, y, w, h }]

    readonly property int cell: 8       // ширина столбика сугроба
    readonly property int floorMax: 24
    readonly property int flakeCount: 80
    readonly property color white: "#F4F7FD"
    readonly property color shade: "#B8C6E0"

    property var drift: []              // высоты столбиков
    property var flakes: []
    property var puffs: []
    property var balls: []              // { x, y, r, head, vy, held, spin }
    property real time: 0
    property var held: null
    property real lastX: 0
    property real lastY: 0

    component Lump: Rectangle {
        property real size: 10
        width: size * 2; height: size * 2; radius: size
        color: field.white
        border.width: 1
        border.color: field.shade
    }

    // ---- сугроб ----
    function resize() {
        const need = Math.max(1, Math.ceil(width / cell))
        while (drift.length < need) drift.push(0)
        drift.length = need
        bank.requestPaint()
    }
    onWidthChanged: resize()
    onFloorYChanged: bank.requestPaint()

    function column(px) { return Math.floor(px / cell) }
    function depth(px) {
        const c = column(px)
        return c >= 0 && c < drift.length ? drift[c] : 0
    }
    function pile(px, amount) {
        const c = column(px)
        // потолок у каждого столбика свой, чтобы сугроб не выходил ровной доской
        const roof = i => floorMax * (0.74 + 0.26 * Math.sin(i * 0.41) * Math.sin(i * 0.13 + 1))
        const add = (i, v) => { if (i >= 0 && i < drift.length) drift[i] = Math.min(roof(i), drift[i] + v) }
        add(c, amount); add(c - 1, amount * 0.55); add(c + 1, amount * 0.55)
        add(c - 2, amount * 0.2); add(c + 2, amount * 0.2)
    }
    // есть ли в точке снег, за который можно взяться
    function grabs(px, py) {
        if (ballAt(px, py)) return true
        const h = depth(px)
        return h >= 2 && py >= floorY - h - 4 && py <= floorY + 2
    }

    // ---- снежинки ----
    function fresh(flake, anywhere) {
        flake.x = Math.random() * Math.max(1, width)
        flake.y = anywhere ? Math.random() * Math.max(1, floorY) : -10 - Math.random() * 60
        flake.r = 1.3 + Math.random() * 2.2
        flake.vy = 22 + flake.r * 14
        flake.sway = 8 + Math.random() * 22
        flake.phase = Math.random() * 6.28
        flake.push = 0
        return flake
    }
    function fall(dt) {
        for (let i = 0; i < flakes.length; i++) {
            const f = flakes[i]
            f.y += f.vy * dt
            f.x += (Math.sin(time * 1.3 + f.phase) * f.sway + f.push) * dt
            f.push *= 0.92
            // сугроб мог вырасти выше снежинки, поэтому смотрим только, где она сейчас
            if (f.y >= floorY - depth(f.x)) {
                pile(f.x, f.r * 0.45)
                fresh(f, false)
            }
            if (f.y > height + 6 || f.x < -20 || f.x > width + 20) fresh(f, false)
            const dot = dots.itemAt(i)
            if (dot) { dot.x = f.x - f.r; dot.y = f.y - f.r; dot.width = f.r * 2 }
        }
    }

    // ---- брызги ----
    function puff(px, py, vx, amount) {
        for (let i = 0; i < amount; i++)
            puffs.push({ x: px + Math.random() * 10 - 5, y: py, vx: vx * 0.5 + Math.random() * 90 - 45,
                         vy: -30 - Math.random() * 90, life: 0.5 + Math.random() * 0.4 })
        if (puffs.length > 50) puffs.splice(0, puffs.length - 50)
    }
    function fly(dt) {
        for (const p of puffs) { p.x += p.vx * dt; p.y += p.vy * dt; p.vy += 320 * dt; p.life -= dt }
        puffs = puffs.filter(p => p.life > 0)
        for (let i = 0; i < spray.count; i++) {
            const dot = spray.itemAt(i), p = puffs[i]
            if (!dot) continue
            dot.visible = !!p
            if (p) { dot.x = p.x; dot.y = p.y; dot.opacity = Math.min(1, p.life * 2) }
        }
    }

    // ---- смахивание ----
    function sweep(px, py, vx) {
        let taken = 0
        if (py >= floorY - floorMax - 14 && py <= floorY + 8) {
            for (let c = column(px - 20); c <= column(px + 20); c++) {
                if (c < 0 || c >= drift.length || drift[c] <= 0) continue
                const off = Math.min(drift[c], 7)
                drift[c] -= off
                taken += off
            }
        }
        if (taken > 2) puff(px, py, vx, Math.min(6, Math.ceil(taken / 6)))
        for (const f of flakes)
            if (Math.abs(f.x - px) < 45 && Math.abs(f.y - py) < 45) f.push += vx * 2
        return taken
    }

    // ---- снежки и снеговики ----
    function tall(b) { return b.head ? b.r + b.head * 1.7 : b.r }
    function ballAt(px, py) {
        for (let i = balls.length - 1; i >= 0; i--) {
            const b = balls[i]
            if (Math.abs(px - b.x) <= b.r + 4 && py >= b.y - tall(b) - 4 && py <= b.y + b.r + 4) return b
        }
        return null
    }
    function drop(b, dt) {
        if (b.held) return
        const level = floorY - depth(b.x) * 0.6
        if (b.y + b.r >= level && b.vy === 0) { b.y = level - b.r; return }
        b.vy += 900 * dt
        b.y += b.vy * dt
        if (b.y + b.r < level) return
        b.y = level - b.r
        if (b.vy > 250) puff(b.x, level, 0, 5)
        b.vy = 0
        join(b)
    }
    // два снежка рядом: больший вниз, меньший на голову
    function join(b) {
        if (b.head || !balls.includes(b)) return
        const other = balls.find(o => o !== b && !o.head && !o.held
            && Math.abs(o.x - b.x) < (o.r + b.r) * 1.05 && Math.abs(o.y - b.y) < o.r + b.r)
        if (!other) return
        const low = other.r >= b.r ? other : b, up = low === other ? b : other
        low.head = Math.max(8, Math.min(up.r, low.r * 0.75))
        low.r = Math.max(low.r, 12)
        balls = balls.filter(o => o !== up)
        puff(low.x, low.y - low.r, 0, 10)
    }
    function draw() {
        for (let i = 0; i < bodies.count; i++) {
            const item = bodies.itemAt(i), b = balls[i]
            if (!item) continue
            item.visible = !!b
            if (!b) continue
            item.x = b.x; item.y = b.y; item.r = b.r; item.head = b.head; item.spin = b.spin
        }
    }

    // прямоугольники со снегом: по ним отдельное окно настраивает, где ловить мышь
    function measure() {
        const found = []
        let from = -1, high = 0
        for (let c = 0; c <= drift.length; c++) {
            if (c < drift.length && drift[c] >= 2) {
                if (from < 0) from = c
                high = Math.max(high, drift[c])
            } else if (from >= 0) {
                found.push({ x: from * cell, y: Math.round(floorY - high - 4),
                             w: (c - from) * cell, h: Math.round(high + 6) })
                from = -1
                high = 0
            }
        }
        for (const b of balls)
            found.push({ x: Math.round(b.x - b.r - 4), y: Math.round(b.y - tall(b) - 4),
                         w: Math.round(b.r * 2 + 8), h: Math.round(tall(b) + b.r + 8) })
        if (JSON.stringify(found) !== JSON.stringify(hit)) hit = found
    }

    function step(dt) {
        time += dt
        fall(dt)
        fly(dt)
        for (const b of balls.slice()) drop(b, dt)
        draw()
    }

    Component.onCompleted: {
        const list = []
        for (let i = 0; i < flakeCount; i++) list.push(fresh({}, true))
        flakes = list
        resize()
    }

    Timer { interval: 40; repeat: true; running: field.running; onTriggered: field.step(0.04) }
    Timer {
        interval: 250; repeat: true; running: field.running
        // пока кнопка зажата, область не меняем: мышь уже наша
        onTriggered: { bank.requestPaint(); if (!pointer.pressed) field.measure() }
    }

    Canvas {
        id: bank
        y: field.floorY - field.floorMax
        width: field.width
        height: field.floorMax + 2
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const h = field.drift, base = field.floorMax + 1
            const seen = i => i >= 0 && i < h.length ? h[i] : 0
            ctx.beginPath()
            ctx.moveTo(0, base)
            let px = 0, py = base - seen(0)
            ctx.lineTo(px, py)
            for (let i = 0; i < h.length; i++) {
                const nx = i * field.cell + field.cell / 2, ny = base - (seen(i - 1) + 2 * seen(i) + seen(i + 1)) / 4
                ctx.quadraticCurveTo(px, py, (px + nx) / 2, (py + ny) / 2)
                px = nx; py = ny
            }
            ctx.quadraticCurveTo(px, py, width, base)
            ctx.closePath()
            ctx.fillStyle = field.white
            ctx.fill()
            ctx.strokeStyle = field.shade
            ctx.lineWidth = 1
            ctx.stroke()
        }
    }

    Repeater {
        id: bodies
        model: 8
        Item {
            id: body
            property real r: 8
            property real head: 0
            property real spin: 0
            visible: false

            // руки-веточки
            Repeater {
                model: body.head ? 2 : 0
                Rectangle {
                    required property int index
                    x: index ? body.r * 0.7 : -body.r * 0.7 - width
                    y: -body.r * 0.55
                    width: body.r * 0.9; height: 2; color: "#8A6248"
                    transformOrigin: index ? Item.Left : Item.Right
                    rotation: index ? -30 : 30
                }
            }
            Lump {
                x: -body.r; y: -body.r; size: body.r
                Rectangle {     // след от катания
                    visible: !body.head
                    x: parent.width / 2 - 2 + Math.cos(body.spin) * body.r * 0.5
                    y: parent.height / 2 - 2 + Math.sin(body.spin) * body.r * 0.5
                    width: 4; height: 4; radius: 2; color: field.shade
                }
            }
            Item {
                visible: body.head > 0
                y: -body.r - body.head * 0.7
                Lump { x: -body.head; y: -body.head; size: body.head }
                Repeater {
                    model: 2
                    Rectangle {
                        required property int index
                        x: (index ? 0.3 : -0.3) * body.head - 1.5; y: -body.head * 0.3
                        width: 3; height: 3; radius: 1.5; color: "#232733"
                    }
                }
                Rectangle { x: -1; y: -1; width: body.head * 0.9; height: 3; radius: 1.5; color: "#F0955A"; rotation: 8; transformOrigin: Item.Left }
                Rectangle { x: -body.head * 0.85; y: body.head * 0.6; width: body.head * 1.7; height: Math.max(3, body.head * 0.3); radius: height / 2; color: field.scarf }
                Rectangle { x: body.head * 0.3; y: body.head * 0.7; width: Math.max(3, body.head * 0.28); height: body.head * 0.8; radius: 2; color: field.scarf }
            }
        }
    }

    Repeater {
        id: spray
        model: 50
        Rectangle { visible: false; width: 3; height: 3; radius: 1.5; color: field.white }
    }
    Repeater {
        id: dots
        model: field.flakeCount
        Rectangle { height: width; radius: width / 2; color: field.white; opacity: 0.85 }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        containmentMask: QtObject {
            function contains(point: point): bool { return field.grabs(point.x, point.y) }
        }
        onEntered: { field.lastX = mouseX; field.lastY = mouseY }
        onPressed: mouse => {
            field.lastX = mouse.x
            field.lastY = mouse.y
            const found = field.ballAt(mouse.x, mouse.y)
            if (mouse.button === Qt.RightButton) {
                if (found) {
                    field.puff(found.x, found.y, 0, 14)
                    field.balls = field.balls.filter(b => b !== found)
                } else field.sweep(mouse.x, mouse.y, 0)
                return
            }
            if (found) field.held = found
            else if (field.sweep(mouse.x, mouse.y, 0) > 0 && field.snowmen) {
                field.held = { x: mouse.x, y: mouse.y, r: 7, head: 0, vy: 0, held: true, spin: 0 }
                field.balls = field.balls.concat([field.held]).slice(-8)
            }
            if (field.held) field.held.held = true
        }
        onPositionChanged: mouse => {
            const dx = mouse.x - field.lastX, dy = mouse.y - field.lastY
            field.lastX = mouse.x
            field.lastY = mouse.y
            const b = field.held
            if (!b) { field.sweep(mouse.x, mouse.y, dx); return }
            // катим: снежок растёт от пути и от собранного по дороге снега
            const taken = field.sweep(mouse.x, mouse.y + b.r, dx)
            if (!b.head) b.r = Math.min(30, b.r + Math.hypot(dx, dy) * 0.012 + taken * 0.03)
            b.spin += dx / b.r
            b.x = mouse.x
            b.y = mouse.y
            field.draw()
        }
        onReleased: {
            const b = field.held
            field.held = null
            if (!b) return
            b.held = false
            b.vy = 1        // не ноль: пусть упадёт с того места, где отпустили
            field.join(b)
            field.measure()
        }
    }
}
