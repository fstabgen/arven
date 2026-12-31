import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"
import "js/Desk.js" as Desk

// Рабочий стол: значки программ и мини-папки поверх обоев, под окнами.
Item {
    id: desk
    property var shell
    property var items: Desk.defaults(8)
    property var names: ({})          // свои подписи ярлыков: { id: имя }
    property var history: []          // для «Отменить»
    property bool ready: false        // файл прочитан, можно рисовать
    property int size: 1              // 0 мелкие, 1 средние, 2 крупные
    property bool hidden: false
    // размер сетки заполняет окно стола
    property int cols: 12
    property int rows: 7
    readonly property var shown: Desk.fit(items, cols, rows)
    readonly property int cellW: [84, 100, 124][size]
    readonly property int cellH: cellW + 8
    property real icon: [36, 48, 64][size]
    readonly property int speed: shell && shell.settings && shell.settings.animations.enabled ? 170 : 0
    Behavior on icon { NumberAnimation { duration: desk.speed; easing.type: Easing.OutCubic } }

    property point incoming: Qt.point(-1, -1)   // «Пуск» тянет программу над этой точкой
    property var dropped: ({})                  // откуда новому значку вылетать
    signal launcherRequested()

    function save() {
        const own = {}
        for (const id in names) if (Desk.find(items, id) >= 0) own[id] = names[id]
        store.setText(JSON.stringify({ size: size, hidden: hidden, names: own, items: items }, null, 2))
    }
    function remember() { history = history.concat([{ items: items, names: names }]).slice(-20) }
    function change(next) {
        if (JSON.stringify(next) === JSON.stringify(items)) return
        remember()
        items = next
        save()
    }
    function undo() {
        const last = history[history.length - 1]
        if (!last) return
        history = history.slice(0, -1)
        names = last.names
        items = last.items
        save()
    }
    // из «Пуска»: x и y — точка на экране; без них кладём на свободное место
    function add(id, x, y) {
        const cell = x === undefined ? null : cellAt(x, y)
        if (cell) dropped[id] = Qt.point(x - cellW / 2, y - 12 - icon / 2)
        hidden = false
        change(Desk.add(shown, id, cell ? cell.col : undefined, cell ? cell.row : undefined, cols, rows))
    }

    readonly property var panel: shell && shell.settings ? shell.settings.panel : null
    readonly property bool docked: panel !== null && panel.mode === "dock"
    readonly property int above: panel && !docked && panel.position === "top" ? panel.height + 16 : 12
    readonly property int below: !panel ? 64 : docked ? shell.dockHeight + 16 : panel.position === "top" ? 12 : panel.height + 16
    function cellAt(x, y) { return { col: Math.floor((x - 12) / cellW), row: Math.floor((y - above) / cellH) } }
    function cellPoint(col, row) { return Qt.point(12 + col * cellW, above + row * cellH) }

    function entry(id) { return DesktopEntries.heuristicLookup(id) }
    function name(id) { const found = entry(id); return found ? found.name : id }
    function title(id) { return names[id] || name(id) }
    function label(item) { return item.apps ? item.folder : title(item.id) }
    function picture(id) { const found = entry(id); return Quickshell.iconPath(found ? found.icon : id, "application-x-executable") }
    function launch(id) {
        const found = entry(id)
        if (!found) return
        if (found.runInTerminal)
            Quickshell.execDetached(["sh", "-c", shell.settings.apps.terminal + ' -e "$@"', "sh"].concat(Array.from(found.command)))
        else found.execute()
    }
    function rename(id, text) {
        const next = Object.assign({}, names)
        if (!text || text === name(id)) delete next[id]
        else next[id] = text
        if (next[id] === names[id]) return
        remember()
        names = next
        save()
    }
    function settingsPage(page) { Quickshell.execDetached(["env", "ARVEN_PAGE=" + page, "quickshell", "-p", shell.root + "/settings-ui"]) }

    FileView {
        id: store
        path: desk.shell.configDir + "/desktop.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const saved = JSON.parse(text())
                desk.names = saved.names || {}
                desk.items = saved.items
                desk.size = Math.max(0, Math.min(2, saved.size ?? 1))
                desk.hidden = saved.hidden === true
            } catch (error) { console.warn(error) }
            desk.ready = true
        }
        onLoadFailed: desk.ready = true
    }

    // поле переименования: Enter или щелчок мимо сохраняет, Esc отменяет
    component NameEdit: Rectangle {
        id: edit
        property string initial
        property bool finished: false
        signal done(string text)
        signal cancelled()
        implicitHeight: field.implicitHeight + 8
        radius: 8
        color: Style.bg
        border.width: 1
        border.color: Style.accent
        function finish(keep) {
            if (finished) return
            finished = true
            if (keep) done(field.text.trim())
            else cancelled()
        }
        TextInput {
            id: field
            anchors { fill: parent; margins: 4 }
            clip: true
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            maximumLength: 40
            color: Style.text
            selectionColor: Style.accent
            selectedTextColor: Style.onAccent
            selectByMouse: true
            font.pixelSize: 12
            Component.onCompleted: {
                text = edit.initial
                Qt.callLater(() => { field.forceActiveFocus(); field.selectAll() })
            }
            Keys.onEscapePressed: edit.finish(false)
            onAccepted: edit.finish(true)
            onActiveFocusChanged: if (!activeFocus) edit.finish(true)
        }
    }

    // карточка меню; пункт: { text, run, sub, mark, hint, off } или { sep: true }
    component MenuCard: Rectangle {
        id: card
        property var actions: []
        property int openRow: -1
        signal chosen(var action)
        signal hovered(int row, var action, real y)
        width: 264
        height: column.implicitHeight + 12
        radius: 16
        color: Style.bg
        border.width: 1
        border.color: Style.line
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Column {
            id: column
            x: 6
            y: 6
            width: card.width - 12
            Repeater {
                model: card.actions.length
                Item {
                    id: row
                    required property int index
                    readonly property var action: card.actions[index] || ({})
                    readonly property bool off: action.off === true
                    width: column.width
                    height: action.sep ? 9 : 32
                    Rectangle {
                        visible: row.action.sep === true
                        anchors.centerIn: parent
                        width: parent.width - 16
                        height: 1
                        color: Style.line
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: !row.action.sep && !row.off && (over.containsMouse || card.openRow === row.index) ? Style.soft : "transparent"
                    }
                    Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: row.action.mark || ""; color: Style.accent; font.pixelSize: 13 }
                    Text {
                        x: 30
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.action.text || ""
                        color: row.off ? Style.muted : Style.text
                        opacity: row.off ? 0.6 : 1
                        font.pixelSize: 13
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        text: row.action.sub ? "›" : row.action.hint || ""
                        color: Style.muted
                        font.pixelSize: row.action.sub ? 17 : 11
                    }
                    MouseArea {
                        id: over
                        anchors.fill: parent
                        enabled: !row.action.sep
                        hoverEnabled: true
                        onEntered: card.hovered(row.index, row.action, row.y)
                        onClicked: {
                            if (row.action.sub) card.hovered(row.index, row.action, row.y)
                            else if (!row.off) card.chosen(row.action)
                        }
                    }
                }
            }
        }
    }

    Loader {
        active: desk.panel !== null && Quickshell.screens.length > 0
        sourceComponent: PanelWindow {
            id: window
            screen: Quickshell.screens[0]
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "arven-desktop"
            // щелчок по столу отдаёт ему клавиатуру: F2, Delete, стрелки, переименование
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            // ---- что выбрано и открыто ----
            property var picked: []          // ключи выделенных значков
            property var cut: []             // вырезанные
            property string openedKey: ""    // раскрытая папка
            property string showing: ""      // она же, пока закрывается
            property string editing: ""      // значок, чья подпись редактируется
            property bool editingTitle: false
            property string editingApp: ""   // программа внутри папки
            property var menu: null          // { x, y, actions }
            property var sub: null           // раскрытое подменю: { row, actions, y }
            property var info: null          // окошко «Свойства»: { title, lines }

            onOpenedKeyChanged: {
                if (openedKey !== "") showing = openedKey
                editingTitle = false
                editingApp = ""
            }
            onMenuChanged: { sub = null; closeSub.stop() }

            // ---- значки живут в модели, чтобы переезжать, а не пересоздаваться ----
            property var byKey: ({})         // ключ -> { item, at }
            property var born: ({})          // откуда вылетает новый значок
            property var into: ({})          // куда улетает пропавший
            property int serial: 0
            property bool first: true
            ListModel { id: tiles }
            readonly property var layout: desk.ready ? desk.shown : []
            onLayoutChanged: sync()
            Component.onCompleted: sync()

            function sync() {
                if (!desk.ready) return
                const previous = Object.keys(byKey).map(key => ({ key: key, item: byKey[key].item }))
                const found = Desk.match(previous, desk.shown, serial)
                serial = found.serial
                const next = {}, from = {}, to = {}
                desk.shown.forEach((item, i) => next[found.keys[i]] = { item: item, at: i })
                const home = item => desk.cellPoint(item.col, item.row)
                for (const key in next) {
                    if (byKey[key] || next[key].item.apps) continue
                    const folder = previous.find(old => (old.item.apps || []).includes(key))
                    if (desk.dropped[key]) from[key] = desk.dropped[key]
                    else if (folder) from[key] = home((next[folder.key] || folder).item)
                }
                for (const key in byKey) {
                    if (next[key]) continue
                    const folder = Object.keys(next).find(k => (next[k].item.apps || []).includes(key))
                    if (folder) to[key] = home(next[folder].item)
                }
                desk.dropped = ({})
                born = from
                into = to
                byKey = next
                const have = {}
                for (let i = 0; i < tiles.count; i++) have[tiles.get(i).key] = true
                for (const key of found.keys) if (!have[key]) tiles.append({ key: key })
                picked = picked.filter(key => next[key])
                cut = cut.filter(key => next[key])
                if (openedKey !== "" && !(next[openedKey] && next[openedKey].item.apps)) openedKey = ""
                if (editing !== "" && !next[editing]) editing = ""
                first = false
                sweeper.restart()
            }
            Timer {       // улетевшие значки убираем после анимации
                id: sweeper
                interval: desk.speed * 2 + 60
                onTriggered: {
                    for (let i = tiles.count - 1; i >= 0; i--)
                        if (!window.byKey[tiles.get(i).key]) tiles.remove(i)
                }
            }

            function indices(keys) { return (keys || picked).filter(key => byKey[key]).map(key => byKey[key].at).sort((a, b) => a - b) }
            function keyAt(at) { return Object.keys(byKey).find(key => byKey[key].at === at) || "" }

            // ---- действия ----
            function commit() { keyboard.forceActiveFocus() }   // незаконченное переименование сохраняется
            function open(key) {
                const found = byKey[key]
                if (!found) return
                if (found.item.apps) { openedKey = key; return }
                openedKey = ""
                flash.play(found.item)
                desk.launch(found.item.id)
            }
            function startRename(key) {
                const found = byKey[key]
                if (!found) return
                commit()
                picked = [key]
                if (!found.item.apps) { openedKey = ""; editing = key; return }
                openedKey = key
                editingTitle = true
            }
            function erase(keys) { desk.change(Desk.remove(desk.shown, indices(keys))) }
            function cutOut(keys) { cut = keys.slice(); openedKey = "" }
            function pasteAt(x, y) {
                const cell = desk.cellAt(x, y), chosen = cut.slice()
                cut = []
                desk.change(Desk.paste(desk.shown, indices(chosen), cell.col, cell.row, desk.cols, desk.rows))
                picked = chosen
            }
            function newFolder(x, y) {
                const cell = desk.cellAt(x, y)
                desk.hidden = false
                desk.change(Desk.newFolder(desk.shown, cell.col, cell.row, desk.cols, desk.rows, "Новая папка"))
                const key = keyAt(desk.shown.length - 1)
                picked = [key]
                editing = key
            }
            function refresh() { store.reload(); blink.restart() }
            function arrange(byType) {
                desk.change(Desk.sort(desk.shown, desk.shown.map(item => desk.label(item)), byType, desk.rows))
            }
            function showInfo(id, folder) {
                if (folder) {
                    info = { title: folder.folder, id: "", lines: ["Папка на рабочем столе",
                        "Программ внутри: " + folder.apps.length, folder.apps.map(app => desk.title(app)).join(", ")] }
                    return
                }
                const found = desk.entry(id)
                info = { title: desk.title(id), id: id, lines: !found ? ["Программа не найдена: " + id] : [
                    "Программа: " + found.name,
                    found.comment || found.genericName || "",
                    found.command ? "Команда: " + Array.from(found.command).join(" ") : "",
                    "Ярлык: " + found.id + ".desktop"
                ].filter(line => line) }
            }

            // ---- меню ----
            function showMenu(x, y, actions) { menu = { x: x, y: y, actions: actions } }
            function deskMenu(x, y) {
                const sizes = ["Мелкие значки", "Средние значки", "Крупные значки"]
                    .map((text, i) => ({ text: text, mark: desk.size === i ? "●" : "", run: () => { desk.size = i; desk.save() } })).reverse()
                showMenu(x, y, [
                    { text: "Вид", sub: sizes.concat([
                        { sep: true },
                        { text: "Отображать значки", mark: desk.hidden ? "" : "✓", run: () => { desk.hidden = !desk.hidden; desk.save() } },
                        { text: "Вернуть стандартные", run: () => desk.change(Desk.defaults(desk.rows)) }
                    ]) },
                    { text: "Сортировка", sub: [
                        { text: "По имени", run: () => arrange(false) },
                        { text: "По типу", run: () => arrange(true) },
                        { sep: true },
                        { text: "Убрать пропуски", run: () => desk.change(Desk.tidy(desk.shown, desk.rows)) }
                    ] },
                    { text: "Обновить", hint: "F5", run: () => refresh() },
                    { sep: true },
                    { text: "Отменить", hint: "Ctrl+Z", off: !desk.history.length, run: () => desk.undo() },
                    { text: "Вставить", hint: "Ctrl+V", off: !cut.length, run: () => pasteAt(x, y) },
                    { sep: true },
                    { text: "Создать", sub: [
                        { text: "Папку", run: () => newFolder(x, y) },
                        { text: "Ярлык программы…", run: () => desk.launcherRequested() }
                    ] },
                    { text: "Открыть терминал", run: () => Quickshell.execDetached(["sh", "-c", desk.shell.settings.apps.terminal]) },
                    { sep: true },
                    { text: "Параметры экрана", run: () => desk.settingsPage("Экраны") },
                    { text: "Персонализация", run: () => desk.settingsPage("Обои и цвета") }
                ])
            }
            function tileMenu(key, x, y) {
                const chosen = picked.slice()
                const cutting = { text: "Вырезать", hint: "Ctrl+X", run: () => cutOut(chosen) }
                if (chosen.length > 1) {
                    const apps = chosen.filter(k => byKey[k] && !byKey[k].item.apps)
                    showMenu(x, y, [
                        { text: "Открыть (" + apps.length + ")", hint: "Enter", off: !apps.length, run: () => apps.forEach(k => open(k)) },
                        { sep: true },
                        { text: "Сложить в папку", off: apps.length < 2, run: () => desk.change(Desk.group(desk.shown, indices(chosen), Desk.freshName(desk.shown, "Папка"))) },
                        cutting,
                        { text: "Удалить ярлыки", hint: "Del", run: () => erase(chosen) }
                    ])
                    return
                }
                const item = byKey[key].item
                const tail = [
                    cutting,
                    { text: "Переименовать", hint: "F2", run: () => startRename(key) },
                    { text: item.apps ? "Удалить" : "Удалить ярлык", hint: "Del", run: () => erase([key]) },
                    { sep: true },
                    { text: "Свойства", run: () => showInfo(item.id, item.apps ? item : null) }
                ]
                showMenu(x, y, [{ text: "Открыть", hint: "Enter", run: () => open(key) }]
                    .concat(item.apps ? [{ text: "Разобрать папку", off: !item.apps.length,
                        run: () => desk.change(Desk.dissolve(desk.shown, byKey[key].at, desk.cols, desk.rows)) }] : [])
                    .concat([{ sep: true }], tail))
            }

            // ---- мышь на значке ----
            property string anchor: ""       // значок, за который тянут
            property point grabbed
            property bool dragging: false
            property bool moved: false
            property bool doubled: false
            property bool wasSole: false     // был единственным выделенным ещё до нажатия
            property real dragX: 0
            property real dragY: 0
            property string target: ""       // значок, в который сейчас бросят
            property var ghosts: []          // клетки, куда встанут значки
            signal settled(real dx, real dy)

            Timer {       // второе нажатие после паузы переименовывает
                id: slow
                property string key
                interval: Qt.styleHints.mouseDoubleClickInterval + 30
                onTriggered: if (window.picked.length === 1 && window.picked[0] === key) window.startRename(key)
            }

            function press(key, button, modifiers, at) {
                slow.stop()
                wasSole = picked.length === 1 && picked[0] === key && editing === ""
                commit()
                menu = null
                info = null
                anchor = key
                grabbed = at
                moved = false
                doubled = false
                if (button === Qt.LeftButton && modifiers & Qt.ControlModifier)
                    picked = picked.includes(key) ? picked.filter(k => k !== key) : picked.concat([key])
                else if (!picked.includes(key)) picked = [key]
            }
            function landing() {
                const at = desk.cellPoint(byKey[anchor].item.col, byKey[anchor].item.row)
                const cell = desk.cellAt(at.x + dragX + desk.cellW / 2, at.y + dragY + desk.cellH / 2)
                return { col: Desk.clamp(cell.col, desk.cols), row: Desk.clamp(cell.row, desk.rows) }
            }
            function pull(at) {
                const dx = at.x - grabbed.x, dy = at.y - grabbed.y
                if (!dragging && Math.abs(dx) < 8 && Math.abs(dy) < 8) return
                if (!byKey[anchor] || !picked.includes(anchor)) return
                dragging = true
                moved = true
                openedKey = ""
                cut = []
                dragX = dx
                dragY = dy
                const cell = landing(), chosen = indices()
                const result = Desk.move(desk.shown, chosen, byKey[anchor].at, cell.col, cell.row, desk.cols, desk.rows)
                const merging = result.length < desk.shown.length
                target = merging ? keyAt(Desk.taken(desk.shown, cell.col, cell.row, -1)) : ""
                const next = merging ? [] : chosen.map(i => ({ col: result[i].col, row: result[i].row }))
                if (JSON.stringify(next) !== JSON.stringify(ghosts)) ghosts = next
            }
            function stopDrag() { dragging = false; target = ""; ghosts = []; dragX = 0; dragY = 0 }
            function release(key, button, modifiers, at) {
                if (dragging) {
                    const cell = landing(), dx = dragX, dy = dragY
                    const next = Desk.move(desk.shown, indices(), byKey[anchor].at, cell.col, cell.row, desk.cols, desk.rows,
                                           Desk.freshName(desk.shown, "Папка"))
                    stopDrag()
                    settled(dx, dy)      // значки остаются там, где их отпустили, и доезжают до клеток
                    desk.change(next)
                    return
                }
                if (moved || doubled || !byKey[key]) return
                if (button === Qt.RightButton) { openedKey = ""; tileMenu(key, at.x, at.y); return }
                if (modifiers & Qt.ControlModifier) return
                picked = [key]
                if (byKey[key].item.apps) { openedKey = openedKey === key ? "" : key; return }
                openedKey = ""
                if (wasSole) { slow.key = key; slow.restart() }
            }
            function doubleClick(key, button, modifiers) {
                if (button !== Qt.LeftButton || modifiers & Qt.ControlModifier) return
                slow.stop()
                doubled = true
                open(key)
            }

            // ---- клавиатура ----
            Item {
                id: keyboard
                focus: true
                readonly property bool live: Window.active
                onLiveChanged: if (!live) window.menu = null
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    const arrows = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }
                    slow.stop()
                    if (event.key === Qt.Key_Escape) {
                        if (window.menu) window.menu = null
                        else if (window.info) window.info = null
                        else if (window.openedKey !== "") window.openedKey = ""
                        else { window.picked = []; window.cut = [] }
                    } else if (event.key === Qt.Key_F5) window.refresh()
                    else if (ctrl && event.key === Qt.Key_Z) desk.undo()
                    else if (desk.hidden) return      // невидимые значки с клавиатуры не трогаем
                    else if (event.key === Qt.Key_F2 && window.picked.length === 1) window.startRename(window.picked[0])
                    else if (event.key === Qt.Key_Delete) window.erase(window.picked)
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) window.picked.slice().forEach(key => window.open(key))
                    else if (ctrl && event.key === Qt.Key_A) window.picked = Object.keys(window.byKey)
                    else if (ctrl && event.key === Qt.Key_X) window.cutOut(window.picked)
                    else if (ctrl && event.key === Qt.Key_V && window.cut.length) window.pasteAt(pointer.point.position.x, pointer.point.position.y)
                    else if (arrows[event.key] && desk.shown.length) {
                        const from = window.indices()
                        const next = from.length ? Desk.step(desk.shown, from[from.length - 1], arrows[event.key][0], arrows[event.key][1]) : 0
                        window.picked = [window.keyAt(next)]
                    } else return
                    event.accepted = true
                }
            }
            Item { anchors.fill: parent; HoverHandler { id: pointer } }

            Binding { target: desk; property: "cols"; value: Math.max(1, Math.floor((window.width - 24) / desk.cellW)) }
            Binding { target: desk; property: "rows"; value: Math.max(1, Math.floor((window.height - desk.above - desk.below) / desk.cellH)) }

            // ---- пустое место: рамка выделения и меню стола ----
            property bool banding: false
            property rect band
            property var kept: []
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property point from
                onPressed: mouse => {
                    slow.stop()
                    window.commit()
                    window.menu = null
                    window.info = null
                    window.openedKey = ""
                    from = Qt.point(mouse.x, mouse.y)
                    if (mouse.button === Qt.RightButton) {
                        window.picked = []
                        window.deskMenu(mouse.x, mouse.y)
                        return
                    }
                    window.kept = mouse.modifiers & Qt.ControlModifier ? window.picked : []
                    window.picked = window.kept
                }
                onPositionChanged: mouse => {
                    if (!(pressedButtons & Qt.LeftButton) || desk.hidden) return
                    if (!window.banding && Math.abs(mouse.x - from.x) < 5 && Math.abs(mouse.y - from.y) < 5) return
                    const x = Math.max(0, Math.min(width, mouse.x)), y = Math.max(0, Math.min(height, mouse.y))
                    window.banding = true
                    window.band = Qt.rect(Math.min(x, from.x), Math.min(y, from.y), Math.abs(x - from.x), Math.abs(y - from.y))
                    const inside = Desk.inRect(desk.shown, from.x, from.y, x, y, desk.cellW, desk.cellH, desk.above).map(i => window.keyAt(i))
                    const next = window.kept.filter(k => !inside.includes(k)).concat(inside.filter(k => !window.kept.includes(k)))
                    if (next.join("\n") !== window.picked.join("\n")) window.picked = next
                }
                onReleased: window.banding = false
                onCanceled: window.banding = false
            }

            // новогодний снег: над обоями, под значками
            Loader {
                anchors.fill: parent
                active: Season.snow
                sourceComponent: SnowScene { shell: desk.shell; output: window.screen.name }
            }

            // ---- куда встанут значки ----
            component Spot: Rectangle {
                property point at
                x: at.x + 4
                y: at.y + 4
                width: desk.cellW - 8
                height: desk.cellH - 8
                radius: 18
                color: Qt.alpha(Style.accent, 0.12)
                border.width: 1
                border.color: Qt.alpha(Style.accent, 0.6)
            }
            Repeater {
                model: window.ghosts
                Spot {
                    required property var modelData
                    at: desk.cellPoint(modelData.col, modelData.row)
                }
            }
            Spot {
                readonly property var cell: desk.cellAt(desk.incoming.x, desk.incoming.y)
                visible: desk.incoming.x >= 0 && !desk.hidden
                at: desk.cellPoint(Desk.clamp(cell.col, desk.cols), Desk.clamp(cell.row, desk.rows))
                Behavior on x { NumberAnimation { duration: desk.speed / 2 } }
                Behavior on y { NumberAnimation { duration: desk.speed / 2 } }
            }

            // ---- значки ----
            Item {
                id: icons
                anchors.fill: parent
                property real dim: 1
                property real shade: desk.hidden ? 0 : 1
                Behavior on shade { NumberAnimation { duration: desk.speed * 1.5; easing.type: Easing.InOutQuad } }
                opacity: shade * dim
                visible: shade > 0
                enabled: !desk.hidden
                SequentialAnimation {
                    id: blink
                    NumberAnimation { target: icons; property: "dim"; to: 0.15; duration: desk.speed / 2 }
                    NumberAnimation { target: icons; property: "dim"; to: 1; duration: desk.speed }
                }

                Repeater {
                    model: tiles
                    Item {
                        id: tile
                        required property string key
                        readonly property var current: window.byKey[key]
                        property var item: ({ id: "", col: 0, row: 0 })
                        onCurrentChanged: if (current) item = current.item

                        readonly property bool dying: current === undefined
                        readonly property bool isFolder: item.apps !== undefined
                        readonly property bool chosen: window.picked.includes(key)
                        readonly property bool lifted: window.dragging && chosen
                        readonly property bool aimed: window.target === key
                        readonly property point goal: dying && window.into[key] ? window.into[key] : desk.cellPoint(item.col, item.row)

                        property bool ready: false
                        property bool present: false
                        property real px
                        property real py
                        Behavior on px { enabled: tile.ready; NumberAnimation { duration: desk.speed * 1.4; easing.type: Easing.OutCubic } }
                        Behavior on py { enabled: tile.ready; NumberAnimation { duration: desk.speed * 1.4; easing.type: Easing.OutCubic } }
                        function glide(start) {
                            ready = false
                            px = start.x
                            py = start.y
                            ready = true
                            px = Qt.binding(() => tile.goal.x)
                            py = Qt.binding(() => tile.goal.y)
                        }
                        Component.onCompleted: {
                            if (current) item = current.item
                            const start = window.born[key]
                            // при первом показе значки всплывают волной
                            entrance.interval = window.first && desk.speed ? (item.col + item.row) * 35 : 0
                            glide(start || goal)
                            entrance.start()
                        }
                        Timer { id: entrance; onTriggered: tile.present = true }
                        Connections {
                            target: window
                            function onSettled(dx, dy) { if (tile.chosen) tile.glide(Qt.point(tile.goal.x + dx, tile.goal.y + dy)) }
                        }

                        x: px + (lifted ? window.dragX : 0)
                        y: py + (lifted ? window.dragY : 0)
                        width: desk.cellW
                        height: desk.cellH
                        z: lifted ? 10 : 0
                        opacity: !present || dying ? 0 : window.cut.includes(key) ? 0.45 : lifted ? 0.85 : 1
                        scale: !present ? 0.6 : dying ? 0.3 : lifted ? 1.06 : grab.pressed && !window.banding ? 0.95 : 1
                        Behavior on opacity { NumberAnimation { duration: desk.speed } }
                        Behavior on scale { NumberAnimation { duration: desk.speed; easing.type: Easing.OutBack } }

                        Rectangle {
                            anchors { fill: parent; margins: 3 }
                            radius: 20
                            color: tile.aimed ? Qt.alpha(Style.accent, 0.4)
                                 : tile.chosen ? Qt.alpha(Style.accent, grab.containsMouse ? 0.36 : 0.28)
                                 : grab.containsMouse ? Qt.alpha(Style.text, 0.1) : "transparent"
                            border.width: 1
                            border.color: tile.aimed ? Style.accent : tile.chosen ? Qt.alpha(Style.accent, 0.5) : "transparent"
                            Behavior on color { ColorAnimation { duration: desk.speed / 2 } }
                        }
                        Item {
                            id: face
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 12
                            width: desk.icon
                            height: desk.icon
                            scale: tile.aimed ? 1.16 : 1
                            Behavior on scale { NumberAnimation { duration: desk.speed; easing.type: Easing.OutBack } }
                            IconImage {
                                visible: !tile.isFolder
                                implicitSize: desk.icon
                                source: visible && tile.item.id ? desk.picture(tile.item.id) : ""
                            }
                            Rectangle {      // мини-папка: первые четыре значка
                                visible: tile.isFolder
                                anchors.fill: parent
                                radius: width * 0.32
                                color: Qt.alpha(Style.card, 0.85)
                                border.width: tile.isFolder && !tile.item.apps.length ? 1 : 0
                                border.color: Style.muted      // пустую папку видно на любых обоях
                                Grid {
                                    anchors.centerIn: parent
                                    columns: 2
                                    spacing: 2
                                    Repeater {
                                        model: tile.isFolder ? tile.item.apps.slice(0, 4) : []
                                        IconImage {
                                            required property string modelData
                                            implicitSize: desk.icon * 0.36
                                            source: desk.picture(modelData)
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            visible: window.editing !== tile.key
                            anchors { left: parent.left; right: parent.right; margins: 6 }
                            y: desk.icon + 18
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: tile.isFolder || tile.item.id ? desk.label(tile.item) : ""
                            color: "white"
                            style: Text.Outline
                            styleColor: "#80000000"
                            font.pixelSize: 12
                        }

                        MouseArea {
                            id: grab
                            anchors.fill: parent
                            enabled: !tile.dying
                            hoverEnabled: true
                            preventStealing: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            function scene(mouse) { return mapToItem(null, mouse.x, mouse.y) }
                            onPressed: mouse => window.press(tile.key, mouse.button, mouse.modifiers, scene(mouse))
                            onPositionChanged: mouse => { if (pressedButtons & Qt.LeftButton) window.pull(scene(mouse)) }
                            onReleased: mouse => window.release(tile.key, mouse.button, mouse.modifiers, scene(mouse))
                            onDoubleClicked: mouse => window.doubleClick(tile.key, mouse.button, mouse.modifiers)
                            onCanceled: window.stopDrag()
                        }
                    }
                }
            }

            Loader {      // переименование прямо под значком
                active: window.editing !== "" && window.byKey[window.editing] !== undefined
                z: 15
                readonly property point at: active ? desk.cellPoint(window.byKey[window.editing].item.col, window.byKey[window.editing].item.row) : Qt.point(0, 0)
                x: at.x + 2
                y: at.y + desk.icon + 16
                width: desk.cellW - 4
                sourceComponent: NameEdit {
                    initial: desk.label(window.byKey[window.editing].item)
                    onCancelled: window.editing = ""
                    onDone: text => {
                        const key = window.editing, found = window.byKey[key]
                        window.editing = ""
                        if (!found) return
                        if (!found.item.apps) { desk.rename(key, text); return }
                        const next = Desk.copy(desk.shown)
                        next[found.at].folder = text || found.item.folder
                        desk.change(next)
                    }
                }
            }

            // ---- рамка выделения ----
            Rectangle {
                x: window.band.x
                y: window.band.y
                width: window.band.width
                height: window.band.height
                z: 12
                radius: 6
                color: Qt.alpha(Style.accent, 0.18)
                border.width: 1
                border.color: Style.accent
                opacity: window.banding ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: desk.speed } }
            }

            // ---- запуск: значок разлетается ----
            IconImage {
                id: flash
                z: 14
                opacity: 0
                visible: opacity > 0
                function play(item) {
                    const at = desk.cellPoint(item.col, item.row)
                    x = at.x + (desk.cellW - desk.icon) / 2
                    y = at.y + 12
                    implicitSize = desk.icon
                    source = desk.picture(item.id)
                    if (desk.speed) burst.restart()
                }
                ParallelAnimation {
                    id: burst
                    NumberAnimation { target: flash; property: "scale"; from: 1; to: 2.2; duration: desk.speed * 2.5; easing.type: Easing.OutCubic }
                    NumberAnimation { target: flash; property: "opacity"; from: 0.8; to: 0; duration: desk.speed * 2.5 }
                }
            }

            // ---- раскрытая папка: значки выливаются из маленькой в большое окошко рядом ----
            Loader {
                active: window.showing !== "" && window.byKey[window.showing] !== undefined && window.byKey[window.showing].item.apps !== undefined
                z: 16
                sourceComponent: Rectangle {
                    id: flyout
                    readonly property var folder: window.byKey[window.showing] ? window.byKey[window.showing].item : null
                    readonly property var apps: folder ? folder.apps : []
                    readonly property bool open: window.openedKey !== "" && window.openedKey === window.showing
                    readonly property int across: Math.min(3, Math.max(2, Math.ceil(Math.sqrt(apps.length))))
                    readonly property point from: folder ? desk.cellPoint(folder.col, folder.row) : Qt.point(0, 0)
                    readonly property bool leftSide: from.x + desk.cellW + width + 8 > window.width
                    property bool animate: true
                    property real pour: 0
                    Behavior on pour { enabled: flyout.animate; NumberAnimation { duration: desk.speed * 1.7; easing.type: Easing.OutCubic } }
                    function replay() {
                        animate = false
                        pour = 0
                        animate = true
                        pour = Qt.binding(() => flyout.open ? 1 : 0)
                    }
                    Component.onCompleted: replay()
                    Connections { target: window; function onShowingChanged() { flyout.replay() } }

                    visible: pour > 0.01
                    enabled: open
                    width: across * desk.cellW + 24
                    height: Math.max(1, Math.ceil(apps.length / across)) * desk.cellH + 52
                    x: leftSide ? from.x - width - 8 : from.x + desk.cellW + 8
                    y: Math.max(8, Math.min(from.y, window.height - height - desk.below))
                    radius: 32
                    color: Qt.alpha(Style.bg, 0.96)
                    border.width: 1
                    border.color: Style.line
                    opacity: Math.min(1, pour * 2)
                    scale: 0.6 + 0.4 * pour
                    transformOrigin: leftSide ? Item.TopRight : Item.TopLeft
                    Behavior on height { enabled: flyout.pour === 1; NumberAnimation { duration: desk.speed; easing.type: Easing.OutCubic } }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: { window.commit(); window.menu = null }
                    }

                    Rectangle {      // название папки: щелчок переименовывает
                        visible: !window.editingTitle
                        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 10 }
                        width: Math.min(caption.implicitWidth + 24, parent.width - 24)
                        height: 28
                        radius: 14
                        color: rename.containsMouse ? Style.soft : "transparent"
                        Text {
                            id: caption
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: flyout.folder ? flyout.folder.folder : ""
                            textFormat: Text.PlainText
                            color: Style.text
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            id: rename
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.IBeamCursor
                            onClicked: { window.commit(); window.editingTitle = true }
                        }
                    }
                    Loader {
                        active: window.editingTitle && flyout.open
                        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 10 }
                        width: parent.width - 40
                        sourceComponent: NameEdit {
                            initial: flyout.folder.folder
                            onCancelled: window.editingTitle = false
                            onDone: text => {
                                window.editingTitle = false
                                const found = window.byKey[window.showing]
                                if (!found || !text) return
                                const next = Desk.copy(desk.shown)
                                next[found.at].folder = text
                                desk.change(next)
                            }
                        }
                    }
                    Text {
                        visible: !flyout.apps.length
                        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: 14 }
                        text: "Перетащи сюда значок"
                        color: Style.muted
                        font.pixelSize: 12
                    }
                    Repeater {
                        model: flyout.apps
                        Item {
                            id: app
                            required property string modelData
                            required property int index
                            readonly property real homeX: 12 + (index % flyout.across) * desk.cellW
                            readonly property real homeY: 44 + Math.floor(index / flyout.across) * desk.cellH
                            property real offX: 0
                            property real offY: 0
                            Behavior on offX { enabled: !out.pressed; NumberAnimation { duration: desk.speed; easing.type: Easing.OutCubic } }
                            Behavior on offY { enabled: !out.pressed; NumberAnimation { duration: desk.speed; easing.type: Easing.OutCubic } }
                            // старт там, где лежит маленькая папка
                            x: homeX * flyout.pour + (flyout.from.x - flyout.x) * (1 - flyout.pour) + offX
                            y: homeY * flyout.pour + (flyout.from.y - flyout.y) * (1 - flyout.pour) + offY
                            width: desk.cellW
                            height: desk.cellH
                            z: out.moved ? 10 : 0
                            scale: out.moved && out.pressed ? 1.06 : out.pressed ? 0.95 : 1
                            Behavior on scale { NumberAnimation { duration: desk.speed; easing.type: Easing.OutBack } }

                            Rectangle {
                                anchors { fill: parent; margins: 3 }
                                radius: 20
                                color: out.containsMouse ? Qt.alpha(Style.text, 0.1) : "transparent"
                            }
                            IconImage { anchors.horizontalCenter: parent.horizontalCenter; y: 12; implicitSize: desk.icon; source: desk.picture(app.modelData) }
                            Text {
                                visible: window.editingApp !== app.modelData
                                anchors { left: parent.left; right: parent.right; margins: 6 }
                                y: desk.icon + 18
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: desk.title(app.modelData)
                                color: Style.text
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: out
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                property point start
                                property bool moved: false
                                onPressed: mouse => {
                                    window.commit()
                                    window.menu = null
                                    start = mapToItem(null, mouse.x, mouse.y)
                                    moved = false
                                }
                                onPositionChanged: mouse => {
                                    if (!(pressedButtons & Qt.LeftButton)) return
                                    const at = mapToItem(null, mouse.x, mouse.y)
                                    if (!moved && Math.abs(at.x - start.x) < 8 && Math.abs(at.y - start.y) < 8) return
                                    moved = true
                                    app.offX = at.x - start.x
                                    app.offY = at.y - start.y
                                    const inside = at.x > flyout.x && at.x < flyout.x + flyout.width && at.y > flyout.y && at.y < flyout.y + flyout.height
                                    const cell = desk.cellAt(at.x, at.y)
                                    window.ghosts = inside ? [] : [{ col: Desk.clamp(cell.col, desk.cols), row: Desk.clamp(cell.row, desk.rows) }]
                                }
                                onCanceled: { moved = false; app.offX = 0; app.offY = 0; window.ghosts = [] }
                                onDoubleClicked: mouse => {
                                    if (mouse.button !== Qt.LeftButton) return
                                    desk.launch(app.modelData)
                                    window.openedKey = ""
                                }
                                onReleased: mouse => {
                                    const at = mapToItem(null, mouse.x, mouse.y), id = app.modelData
                                    const found = window.byKey[window.showing]
                                    if (!found) return
                                    const index = found.at
                                    if (moved) {
                                        window.ghosts = []
                                        const inside = at.x > flyout.x && at.x < flyout.x + flyout.width && at.y > flyout.y && at.y < flyout.y + flyout.height
                                        if (inside) { app.offX = 0; app.offY = 0; return }
                                        const cell = desk.cellAt(at.x, at.y)
                                        desk.dropped[id] = Qt.point(at.x - desk.cellW / 2, at.y - desk.cellH / 2)
                                        window.openedKey = ""
                                        desk.change(Desk.takeOut(desk.shown, index, id, cell.col, cell.row, desk.cols, desk.rows))
                                        return
                                    }
                                    if (mouse.button !== Qt.RightButton) return
                                    window.showMenu(at.x, at.y, [
                                        { text: "Открыть", run: () => { desk.launch(id); window.openedKey = "" } },
                                        { sep: true },
                                        { text: "Переименовать", run: () => window.editingApp = id },
                                        { text: "Вынести на рабочий стол", run: () => desk.change(Desk.takeOut(desk.shown, index, id, found.item.col, found.item.row, desk.cols, desk.rows)) },
                                        { text: "Удалить ярлык", run: () => desk.change(Desk.removeFromFolder(desk.shown, index, id)) },
                                        { sep: true },
                                        { text: "Свойства", run: () => window.showInfo(id, null) }
                                    ])
                                }
                            }
                            Loader {
                                active: window.editingApp === app.modelData && flyout.open
                                x: 2
                                y: desk.icon + 16
                                width: desk.cellW - 4
                                sourceComponent: NameEdit {
                                    initial: desk.title(app.modelData)
                                    onCancelled: window.editingApp = ""
                                    onDone: text => { const id = app.modelData; window.editingApp = ""; desk.rename(id, text) }
                                }
                            }
                        }
                    }
                }
            }

            // ---- свойства ----
            Rectangle {
                id: about
                property var shownInfo: null
                readonly property var info: window.info
                onInfoChanged: if (info) shownInfo = info
                z: 18
                anchors.centerIn: parent
                width: 380
                height: sheet.implicitHeight + 40
                radius: 24
                color: Style.bg
                border.width: 1
                border.color: Style.line
                opacity: window.info ? 1 : 0
                scale: window.info ? 1 : 0.94
                visible: opacity > 0
                enabled: window.info !== null
                Behavior on opacity { NumberAnimation { duration: desk.speed } }
                Behavior on scale { NumberAnimation { duration: desk.speed; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
                Column {
                    id: sheet
                    x: 20
                    y: 20
                    width: parent.width - 40
                    spacing: 10
                    Row {
                        spacing: 12
                        IconImage {
                            visible: about.shownInfo !== null && about.shownInfo.id !== ""
                            implicitSize: 40
                            source: visible ? desk.picture(about.shownInfo.id) : ""
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: about.shownInfo ? about.shownInfo.title : ""
                            textFormat: Text.PlainText
                            color: Style.text
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }
                    }
                    Rectangle { width: parent.width; height: 1; color: Style.line }
                    Repeater {
                        model: about.shownInfo ? about.shownInfo.lines : []
                        Text {
                            required property string modelData
                            width: sheet.width
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 4
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: modelData
                            color: Style.muted
                            font.pixelSize: 13
                        }
                    }
                    ArButton {
                        anchors.right: parent.right
                        text: "Закрыть"
                        primary: true
                        onClicked: window.info = null
                    }
                }
            }

            // ---- меню правой кнопки и его подменю ----
            Timer { id: closeSub; interval: 250; onTriggered: window.sub = null }
            MenuCard {
                id: main
                property var last: null
                readonly property var menu: window.menu
                onMenuChanged: if (menu) { last = menu; if (desk.speed) popIn.restart() }
                z: 20
                actions: last ? last.actions : []
                openRow: window.sub ? window.sub.row : -1
                visible: window.menu !== null
                x: last ? Math.max(8, Math.min(last.x, window.width - width - 8)) : 0
                // снизу не помещается — открываем вверх
                y: last ? (last.y + height + 8 > window.height ? Math.max(8, last.y - height) : last.y) : 0
                transformOrigin: Item.TopLeft
                ParallelAnimation {
                    id: popIn
                    NumberAnimation { target: main; property: "scale"; from: 0.94; to: 1; duration: desk.speed; easing.type: Easing.OutCubic }
                    NumberAnimation { target: main; property: "opacity"; from: 0; to: 1; duration: desk.speed * 0.7 }
                }
                onHovered: (row, action, y) => {
                    if (!action.sub) { if (window.sub) closeSub.start(); return }
                    closeSub.stop()
                    window.sub = { row: row, actions: action.sub, y: y }
                }
                onChosen: action => { window.menu = null; action.run() }
            }
            Loader {
                active: window.menu !== null && window.sub !== null
                z: 21
                x: main.x + main.width + 268 > window.width ? main.x - 260 : main.x + main.width - 4
                y: active ? Math.max(8, Math.min(main.y + window.sub.y, window.height - height - 8)) : 0
                sourceComponent: MenuCard {
                    id: second
                    actions: window.sub ? window.sub.actions : []
                    onHovered: closeSub.stop()
                    onChosen: action => { window.menu = null; action.run() }
                    NumberAnimation on opacity { from: 0; to: 1; duration: desk.speed * 0.7 }
                }
            }
        }
    }
}
