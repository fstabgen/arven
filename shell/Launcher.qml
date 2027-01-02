import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"
import "js/Search.js" as Search

// «Пуск»: слева плитки, справа программы и поиск. Строка, начатая с «>», — оболочка команд
// (или Super+Q при открытом «Пуске»).
Scope {
    id: hub
    property var shell
    property bool active: false
    property bool commandMode: false
    property var usage: ({})
    property var userCommands: []
    property var weather: ({ temperature: "—", text: "Укажи город в настройках", city: null, at: 0 })
    readonly property int speed: shell.settings && shell.settings.animations.enabled ? 160 : 0
    property var foundFiles: []
    property string foundFor: ""
    property string pendingQuery: ""
    property string searching: ""

    property bool quiet: false
    property var notices: []
    signal clearNotices()
    signal quietRequested()
    signal screenshot()
    signal clipboard()
    signal session(string name)

    property var desk: null          // рабочий стол: туда переносят программы
    function toggle() { commandMode = false; active = !active }

    // Super+Q: при открытом «Пуске» переключает оболочку команд, иначе открывает терминал
    function terminalKey() {
        if (active) commandMode = !commandMode
        else Quickshell.execDetached(["sh", "-c", shell.settings.apps.terminal])
    }

    onSession: active = false
    onActiveChanged: {
        if (active) { commands.running = true; refreshWeather() }
        else requestFiles("")
    }

    // ---------- поиск файлов ----------
    function requestFiles(text) {
        const query = String(text || "").trim()
        if (commandMode || query.length < 2) {
            fileDebounce.stop()
            foundFiles = []
            foundFor = ""
            return
        }
        pendingQuery = query
        fileDebounce.restart()
    }
    function runFileSearch() {
        const query = pendingQuery.trim()
        if (query.length < 2) return
        searching = query
        fileSearch.command = ["sh", "-c",
            'find "$HOME/Desktop" "$HOME/Documents" "$HOME/Downloads" "$HOME/Pictures" "$HOME/Videos" "$HOME/Music" '
            + '-maxdepth 4 -type f -iname "*$1*" -not -path "*/.*" 2>/dev/null | head -n 20', "sh", query]
        fileSearch.running = true
    }
    Timer { id: fileDebounce; interval: 220; onTriggered: hub.runFileSearch() }
    Process {
        id: fileSearch
        stdout: StdioCollector {
            onStreamFinished: {
                hub.foundFiles = text.split("\n").map(line => line.trim()).filter(line => line)
                hub.foundFor = hub.searching
            }
        }
    }

    function count(id) {
        usage = Search.remember(usage, id, Date.now())
        usageFile.setText(JSON.stringify(usage))
    }

    function inTerminal(args) {
        // команду терминала берём из настроек, остальное передаём как есть
        Quickshell.execDetached(["sh", "-c", shell.settings.apps.terminal + ' -e "$@"', "sh"].concat(args))
    }

    function launch(entry) {
        if (!entry) return
        count(entry.id)
        if (entry.runInTerminal) inTerminal(Array.from(entry.command))
        else entry.execute()
        active = false
    }

    function openFolder(path) {
        Quickshell.execDetached(["xdg-open", path.replace(/^~/, Quickshell.env("HOME"))])
        active = false
    }

    function appList() {
        // служебные ярлыки, которые приезжают вместе с пакетами
        const hidden = shell.settings.launcher.hidden || []
        return Array.from(DesktopEntries.applications.values).filter(e => !e.noDisplay && hidden.indexOf(e.id) < 0)
            .map(e => ({ name: e.name, generic: e.genericName || "", id: e.id,
                         keywords: Array.from(e.keywords || []).join(" "), entry: e }))
    }

    // ---------- строки списка программ ----------
    function appRows(text) {
        const items = appList()
        const row = item => ({ kind: "app", label: item.name, entry: item.entry })
        const query = text.trim()
        if (query) {
            const rows = Search.rank(query, items, 40, usage, Date.now()).map(row)
            const result = Search.calc(query)
            const converted = result === null ? Search.convert(query) : null
            if (result !== null) rows.unshift({ kind: "calc", label: "= " + result, value: result })
            else if (converted !== null) rows.unshift({ kind: "calc", label: "= " + converted, value: converted })
            if (hub.foundFor === query)
                for (const path of hub.foundFiles)
                    rows.push({ kind: "file", label: path.split("/").pop(),
                                hint: path.replace(Quickshell.env("HOME"), "~"), path: path })
            return rows
        }
        const often = Search.frequent(items, usage, 5, Date.now())
        const all = Search.sortByName(items)
        const head = title => ({ kind: "head", label: title })
        return (often.length ? [head("Часто")].concat(often.map(row), [head("Все программы")]) : []).concat(all.map(row))
    }

    // ---------- оболочка команд ----------
    readonly property var builtins: [
        { name: "settings", hint: "настройки", run: () => Quickshell.execDetached(["quickshell", "-p", shell.root + "/settings-ui"]) },
        { name: "screenshot", hint: "снимок области", run: () => hub.screenshot() },
        { name: "clipboard", hint: "история буфера", run: () => hub.clipboard() },
        { name: "terminal", hint: "открыть терминал", run: () => Quickshell.execDetached(["sh", "-c", shell.settings.apps.terminal]) },
        { name: "panel float", hint: "плавающая панель", run: () => shell.save(s => s.panel.mode = "float") },
        { name: "panel solid", hint: "заполненная панель", run: () => shell.save(s => s.panel.mode = "solid") },
        { name: "panel center", hint: "логотип и док по центру", run: () => shell.save(s => s.panel.mode = "center") },
        { name: "panel islands", hint: "панель островами", run: () => shell.save(s => s.panel.mode = "islands") },
        { name: "panel dock", hint: "только док", run: () => shell.save(s => s.panel.mode = "dock") },
        { name: "update", hint: "обновить Arven (без обновления системы)", run: () => inTerminal(["sh", "-c", '"$0"; echo; read -r -p "Enter — закрыть " _', shell.root + "/bin/arven-update"]) },
        { name: "dnd", hint: hub.quiet ? "уведомления скрыты, включить" : "не беспокоить", run: () => hub.quietRequested() },
        { name: "lock", hint: "заблокировать", run: () => hub.session("lock") },
        { name: "logout", hint: "выйти из сеанса", run: () => hub.session("logout") },
        { name: "reboot", hint: "перезагрузить", run: () => hub.session("reboot") },
        { name: "poweroff", hint: "выключить", run: () => hub.session("poweroff") }
    ]

    function commandRows(text) {
        const line = text.replace(/^\s*>?\s*/, "")
        const rows = []
        const create = /^new\s+([A-Za-z0-9_-]+(\.(sh|js|py))?)\s*$/.exec(line)
        if (create) rows.push({ kind: "command", label: "Создать команду " + create[1],
                                run: () => inTerminal([shell.root + "/bin/arven-commands", "new", create[1]]) })
        const space = line.indexOf(" ")
        const word = space < 0 ? line : line.slice(0, space)
        const args = space < 0 ? [] : line.slice(space + 1).split(" ").filter(part => part)
        for (const own of userCommands) {
            if (!own.name.startsWith(word)) continue
            const command = [own.path].concat(own.name === word ? args : [])
            rows.push({ kind: "command", label: own.name, hint: own.hint,
                        run: () => own.terminal ? inTerminal(["sh", "-c", '"$0" "$@"; echo; read -r -p "Enter — закрыть " _'].concat(command))
                                                : Quickshell.execDetached(command) })
        }
        for (const item of builtins)
            if (item.name.startsWith(line)) rows.push({ kind: "command", label: item.name, hint: item.hint, run: item.run })
        if (!line) rows.push({ kind: "head", label: "new имя — создать свою команду" })
        else if (!create)
            rows.push({ kind: "command", label: "В терминале: " + line,
                        run: () => inTerminal(["sh", "-c", line + '; echo; read -r -p "Enter — закрыть " _']) })
        return rows
    }

    function activate(row) {
        if (!row || row.kind === "head") return
        if (row.kind === "app") return launch(row.entry)
        if (row.kind === "file") {
            Quickshell.execDetached(["xdg-open", row.path])
            active = false
            return
        }
        if (row.kind === "calc") Quickshell.execDetached(["wl-copy", row.value])
        active = false
        if (row.run) row.run()
    }

    function refreshWeather() {
        const city = shell.settings.launcher.city.trim()
        if (!city) { weather = { temperature: "—", text: "Укажи город в настройках", city: "", at: 0 }; return }
        if (weather.city === city && Date.now() - weather.at < 1800000) return
        const fail = () => weather = { temperature: "—", text: "Погода недоступна", city: city, at: 0 }
        const get = (url, done) => {
            const request = new XMLHttpRequest()
            request.onreadystatechange = () => {
                if (request.readyState !== XMLHttpRequest.DONE) return
                try { done(JSON.parse(request.responseText)) } catch (error) { fail() }
            }
            request.open("GET", url)
            request.send()
        }
        get("https://geocoding-api.open-meteo.com/v1/search?count=1&language=ru&name=" + encodeURIComponent(city), found => {
            const place = found.results[0]
            get("https://api.open-meteo.com/v1/forecast?current=temperature_2m,weather_code&latitude=" + place.latitude + "&longitude=" + place.longitude, data => {
                const code = data.current.weather_code
                const sky = code === 0 ? "Ясно" : code <= 3 ? "Облачно" : code <= 48 ? "Туман" : code <= 67 ? "Дождь"
                          : code <= 77 ? "Снег" : code <= 82 ? "Ливень" : code <= 86 ? "Снегопад" : "Гроза"
                weather = { temperature: Math.round(data.current.temperature_2m) + "°", text: sky + " · " + place.name, city: city, at: Date.now() }
            })
        })
    }

    FileView {
        id: usageFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/arven/usage.json"
        printErrors: false
        onLoaded: { try { hub.usage = JSON.parse(text()) } catch (error) { console.warn(error) } }
    }

    Process {
        id: commands
        command: [hub.shell.root + "/bin/arven-commands", "list"]
        stdout: StdioCollector { onStreamFinished: hub.userCommands = JSON.parse(text) }
    }

    Loader {
        active: hub.active
        sourceComponent: PanelWindow {
            id: window
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property var panelOptions: hub.shell.settings.panel
            readonly property bool docked: panelOptions.mode === "dock"
            readonly property bool fromTop: !docked && panelOptions.position === "top"
            // сколько места оставить под панель или док
            readonly property int clear: docked ? hub.shell.dockHeight + 14 : panelOptions.height + 9
            property bool trayOpen: false
            property bool notesOpen: false
            // переход к уведомлениям: сначала уходит старое, потом приходит новое
            property real shift: notesOpen ? 1 : 0
            readonly property real leaving: Math.min(1, shift * 2)
            readonly property real coming: Math.max(0, shift * 2 - 1)
            Behavior on shift { NumberAnimation { duration: hub.speed * 2.5; easing.type: Easing.InOutCubic } }
            readonly property string side: docked || panelOptions.mode === "center" || panelOptions.center.split(" ").includes("launcher") ? "center"
                                         : panelOptions.right.split(" ").includes("launcher") ? "right" : "left"
            readonly property var rows: hub.commandMode ? hub.commandRows(input.text) : hub.appRows(input.text)

            function firstRow() {
                const index = rows.findIndex(row => row.kind !== "head")
                return Math.max(0, index)
            }
            function move(delta) {
                let index = list.currentIndex + delta
                while (rows[index] && rows[index].kind === "head") index += delta
                if (rows[index]) list.currentIndex = index
            }

            property var carried: null       // программа, которую тянут на стол
            property real carryX: 0
            property real carryY: 0
            IconImage {
                visible: window.carried !== null
                z: 100
                x: window.carryX - width / 2
                y: window.carryY - height / 2
                implicitSize: 56
                source: window.carried ? Quickshell.iconPath(window.carried.icon, "application-x-executable") : ""
            }

            // щелчок мимо закрывает
            MouseArea { anchors.fill: parent; onClicked: hub.active = false }

            Rectangle {
                id: box
                width: Math.min(748, parent.width - 16)
                height: Math.min(640, parent.height - window.clear - 15)
                x: window.side === "left" ? 8 : window.side === "right" ? parent.width - width - 8 : (parent.width - width) / 2
                y: window.fromTop ? window.clear : parent.height - height - window.clear
                radius: 28
                color: Style.bg
                border.width: 1
                border.color: Style.line
                property real appear: 0
                opacity: appear * (window.carried ? 0.15 : 1)     // пока тянут, стол видно
                transform: Translate { y: (1 - box.appear) * (window.fromTop ? -18 : 18) }
                scale: 0.94 + 0.06 * appear
                transformOrigin: window.fromTop ? Item.Top : Item.Bottom
                Component.onCompleted: rise.start()
                NumberAnimation { id: rise; target: box; property: "appear"; to: 1; duration: hub.speed; easing.type: Easing.OutCubic }
                MouseArea { anchors.fill: parent; onClicked: session.asking = "" }

                // ---------- верхняя панель ----------
                Item {
                    id: header
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                    height: 48
                    // панель уведомлений: по щелчку список встаёт на место плиток
                    Rectangle {
                        width: left.width
                        height: parent.height
                        radius: height / 2
                        color: notesArea.containsMouse ? Style.hover : Style.card
                        Rectangle {
                            x: 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            height: 40
                            radius: 20
                            color: window.notesOpen ? Style.accent : "transparent"
                            Behavior on color { ColorAnimation { duration: hub.speed } }
                            Shape {
                                anchors.centerIn: parent
                                width: 24
                                height: 24
                                scale: 0.85
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: window.notesOpen ? Style.onAccent : Style.text
                                    strokeWidth: 2
                                    fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: "M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9M10.3 21a2 2 0 0 0 3.4 0" }
                                }
                            }
                        }
                        Text {
                            x: 54
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Уведомления"
                            color: Style.text
                            font.pixelSize: 14
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 20
                            anchors.verticalCenter: parent.verticalCenter
                            visible: hub.notices.length > 0
                            text: hub.notices.length
                            color: Style.accent
                            font.pixelSize: 14
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            id: notesArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: window.notesOpen = !window.notesOpen
                        }
                    }
                    ArField {
                        id: input
                        anchors.right: parent.right
                        width: apps.width
                        height: parent.height
                        leftPadding: hub.commandMode ? 38 : 20
                        background: Rectangle {
                            radius: height / 2
                            color: Style.card
                            border.width: input.activeFocus ? 2 : 0
                            border.color: Style.accent
                        }
                        placeholderText: hub.commandMode ? "команда…" : "Найти программу…"
                        font.pixelSize: 15
                        font.family: hub.commandMode ? "JetBrains Mono" : Qt.application.font.family
                        Component.onCompleted: forceActiveFocus()
                        onTextChanged: {
                            if (!hub.commandMode && text.startsWith(">")) {
                                hub.commandMode = true
                                text = text.slice(1)
                            }
                            hub.requestFiles(hub.commandMode ? "" : text)
                            list.currentIndex = window.firstRow()
                        }
                        onAccepted: hub.activate(window.rows[list.currentIndex])
                        Keys.onEscapePressed: {
                            if (session.asking) session.asking = ""
                            else if (hub.commandMode) hub.commandMode = false
                            else hub.active = false
                        }
                        Keys.onUpPressed: window.move(-1)
                        Keys.onDownPressed: window.move(1)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Backspace && text === "" && hub.commandMode) hub.commandMode = false
                        }
                        Text {
                            x: 20
                            anchors.verticalCenter: parent.verticalCenter
                            visible: hub.commandMode
                            text: ">"
                            color: Style.accent
                            font.pixelSize: 16
                            font.family: "JetBrains Mono"
                        }
                    }
                }

                // ---------- слева плитки ----------
                Item {
                    id: left
                    anchors { left: parent.left; top: header.bottom; bottom: parent.bottom; margins: 14; topMargin: 12 }
                    width: tiles.implicitWidth
                    LauncherTiles {
                        id: tiles
                        visible: window.leaving < 1
                        opacity: 1 - window.leaving
                        scale: 1 - 0.08 * window.leaving
                        transformOrigin: Item.Top
                        anchors { left: parent.left; top: parent.top; bottom: media.visible ? media.top : parent.bottom; bottomMargin: media.visible ? 8 : 0 }
                        width: implicitWidth
                        shell: hub.shell
                        service: hub
                    }
                    Loader {
                        id: media
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        active: hub.shell.settings.launcher.media && window.leaving < 1
                        visible: active
                        height: active ? 112 : 0
                        opacity: 1 - window.leaving
                        transform: Translate { y: 24 * window.leaving }
                        sourceComponent: MediaTile { shell: hub.shell }
                    }
                    Loader {
                        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: quick.top; bottomMargin: 8 }
                        active: window.coming > 0
                        opacity: window.coming
                        transform: Translate { y: 28 * (1 - window.coming) }
                        sourceComponent: NoticeList { service: hub }
                    }
                    Loader {
                        id: quick
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        active: window.coming > 0
                        opacity: window.coming
                        transform: Translate { y: 24 * (1 - window.coming) }
                        height: 112
                        sourceComponent: QuickGrid { shell: hub.shell; service: hub }
                    }
                }

                // ---------- справа программы ----------
                Item {
                    id: apps
                    anchors { left: left.right; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 14; topMargin: 12 }

                    ListView {
                        id: list
                        anchors { fill: parent; bottomMargin: 64 }
                        clip: true
                        spacing: 4
                        model: window.rows
                        highlightMoveDuration: 0
                        Component.onCompleted: currentIndex = window.firstRow()
                        onModelChanged: currentIndex = window.firstRow()
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool head: modelData.kind === "head"
                            width: ListView.view.width
                            height: head ? 30 : 48
                            radius: height / 2
                            color: !head && ListView.isCurrentItem ? Style.soft : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            IconImage {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                implicitSize: 28
                                visible: row.modelData.kind === "app" || row.modelData.kind === "file"
                                source: !visible ? "" : row.modelData.kind === "file"
                                    ? Quickshell.iconPath("text-x-generic", "text-x-generic")
                                    : Quickshell.iconPath(row.modelData.entry.icon, "application-x-executable")
                            }
                            Text {
                                x: row.modelData.kind === "app" || row.modelData.kind === "file" ? 54 : 16
                                width: parent.width - x - 16
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.label + (row.modelData.hint ? "  <font color='" + Style.muted + "'>— " + row.modelData.hint.replace(/</g, "&lt;") + "</font>" : "")
                                textFormat: row.modelData.hint ? Text.StyledText : Text.PlainText
                                elide: Text.ElideRight
                                color: row.head ? Style.muted : row.ListView.isCurrentItem ? Style.accent : Style.text
                                font.pixelSize: row.head ? 12 : 14
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !row.head
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                // вбок или долгим нажатием — тащим; вверх и вниз по-прежнему листает
                                property point from
                                property bool carrying: false
                                preventStealing: carrying
                                function follow(mouse) {
                                    const at = mapToItem(null, mouse.x, mouse.y)
                                    window.carryX = at.x
                                    window.carryY = at.y
                                    // стол подсвечивает клетку, куда ляжет значок
                                    const spot = mapToItem(box, mouse.x, mouse.y)
                                    const outside = spot.x < 0 || spot.y < 0 || spot.x > box.width || spot.y > box.height
                                    if (hub.desk) hub.desk.incoming = outside ? Qt.point(-1, -1) : Qt.point(at.x, at.y)
                                }
                                function lift(mouse) {
                                    carrying = true
                                    window.carried = row.modelData.entry
                                    follow(mouse)
                                }
                                onPressed: mouse => { from = Qt.point(mouse.x, mouse.y); carrying = false }
                                onPressAndHold: mouse => {
                                    if (mouse.button === Qt.LeftButton && row.modelData.kind === "app" && !carrying) lift(mouse)
                                }
                                onPositionChanged: mouse => {
                                    if (carrying) { follow(mouse); return }
                                    list.currentIndex = row.index
                                    if (pressedButtons & Qt.LeftButton && row.modelData.kind === "app"
                                            && Math.abs(mouse.x - from.x) > 24 && Math.abs(mouse.y - from.y) < 16) lift(mouse)
                                }
                                onCanceled: {
                                    carrying = false
                                    window.carried = null
                                    if (hub.desk) hub.desk.incoming = Qt.point(-1, -1)
                                }
                                onReleased: mouse => {
                                    if (!carrying) return
                                    const entry = window.carried
                                    window.carried = null
                                    if (hub.desk) hub.desk.incoming = Qt.point(-1, -1)
                                    const at = mapToItem(box, mouse.x, mouse.y)
                                    // отпустили внутри «Пуска» — передумали
                                    if (entry && hub.desk && (at.x < 0 || at.y < 0 || at.x > box.width || at.y > box.height)) {
                                        hub.desk.add(entry.id, window.carryX, window.carryY)
                                        hub.active = false
                                    }
                                }
                                onClicked: mouse => {
                                    if (carrying) return
                                    if (mouse.button === Qt.RightButton && row.modelData.kind === "app") {
                                        pinMenu.entry = row.modelData.entry
                                        session.asking = ""
                                    } else hub.activate(row.modelData)
                                }
                            }
                        }
                    }

                    // правая кнопка по программе
                    Rectangle {
                        id: pinMenu
                        property var entry: null
                        visible: entry !== null
                        anchors.fill: parent
                        color: Qt.alpha(Style.bg, 0.94)
                        radius: 24
                        MouseArea { anchors.fill: parent; onClicked: pinMenu.entry = null }
                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: pinMenu.entry ? pinMenu.entry.name : ""
                                color: Style.text
                                font.pixelSize: 15
                            }
                            ArButton {
                                visible: hub.desk !== null
                                text: "На рабочий стол"
                                onClicked: {
                                    hub.desk.add(pinMenu.entry.id)
                                    pinMenu.entry = null
                                }
                            }
                            ArButton {
                                text: "Закрепить плиткой"
                                onClicked: {
                                    const id = pinMenu.entry.id
                                    hub.shell.save(s => s.launcher.tiles.push({ type: "app", id: id }))
                                    pinMenu.entry = null
                                }
                            }
                            ArButton {
                                readonly property bool docked: pinMenu.entry !== null && hub.shell.settings.panel.pinned.includes(pinMenu.entry.id)
                                text: docked ? "Убрать из дока" : "Закрепить в доке"
                                onClicked: {
                                    const id = pinMenu.entry.id, remove = docked
                                    hub.shell.save(s => s.panel.pinned = remove ? s.panel.pinned.filter(x => x !== id) : s.panel.pinned.concat([id]))
                                    pinMenu.entry = null
                                }
                            }
                        }
                    }

                    // ---------- нижняя панель поверх списка ----------
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 56
                        radius: 28
                        color: Style.card
                        MouseArea { anchors.fill: parent; onClicked: session.asking = "" }

                        Rectangle {
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            height: 40
                            radius: gear.pressed ? 12 : 20
                            color: gear.containsMouse ? Style.hover : "transparent"
                            Shape {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: Style.text
                                    strokeWidth: 1.6
                                    fillColor: "transparent"
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: "M16.50 7.99 L18.87 8.48 L18.87 11.52 L16.50 12.01 L16.01 13.17 L17.35 15.20 L15.20 17.35 L13.17 16.01 L12.01 16.50 L11.52 18.87 L8.48 18.87 L7.99 16.50 L6.83 16.01 L4.80 17.35 L2.65 15.20 L3.99 13.17 L3.50 12.01 L1.13 11.52 L1.13 8.48 L3.50 7.99 L3.99 6.83 L2.65 4.80 L4.80 2.65 L6.83 3.99 L7.99 3.50 L8.48 1.13 L11.52 1.13 L12.01 3.50 L13.17 3.99 L15.20 2.65 L17.35 4.80 L16.01 6.83 Z M13 10 A3 3 0 1 1 7 10 A3 3 0 1 1 13 10 Z" }
                                }
                            }
                            MouseArea {
                                id: gear
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: { hub.active = false; hub.builtins[0].run() }
                            }
                        }
                        // в режиме «док» панели нет, поэтому значки из трея живут здесь, за стрелкой
                        Rectangle {
                            id: arrow
                            visible: window.docked
                            x: 52
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            height: 34
                            radius: 10
                            color: window.trayOpen || arrowArea.containsMouse ? Style.hover : "transparent"
                            Shape {
                                anchors.centerIn: parent
                                width: 16
                                height: 10
                                rotation: window.trayOpen ? 0 : 180
                                Behavior on rotation { NumberAnimation { duration: hub.speed } }
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: Style.text
                                    strokeWidth: 2.5
                                    fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: "M2 2l6 6 6-6" }
                                }
                            }
                            MouseArea {
                                id: arrowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: window.trayOpen = !window.trayOpen
                            }
                        }
                        Rectangle {
                            visible: window.docked && window.trayOpen
                            x: 8
                            y: -height - 8
                            width: Math.max(icons.implicitWidth, empty.visible ? empty.implicitWidth : 0) + 16
                            height: 44
                            radius: 14
                            color: Style.side
                            border.width: 1
                            border.color: Style.line
                            MouseArea { anchors.fill: parent }
                            Text {
                                id: empty
                                anchors.centerIn: parent
                                visible: trayItems.count === 0
                                text: "в трее пусто"
                                color: Style.muted
                                font.pixelSize: 13
                            }
                            Row {
                                id: icons
                                anchors.centerIn: parent
                                spacing: 4
                                Repeater {
                                    id: trayItems
                                    model: SystemTray.items
                                    Rectangle {
                                        id: item
                                        required property var modelData
                                        width: 32
                                        height: 32
                                        radius: 8
                                        color: itemArea.containsMouse ? Style.hover : "transparent"
                                        IconImage { anchors.centerIn: parent; implicitSize: 20; source: item.modelData.icon }
                                        MouseArea {
                                            id: itemArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            onClicked: mouse => {
                                                if (mouse.button === Qt.RightButton || item.modelData.onlyMenu) {
                                                    const point = item.mapToItem(null, 0, 0)
                                                    item.modelData.display(window, point.x, point.y)
                                                } else {
                                                    item.modelData.activate()
                                                    hub.active = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Row {
                            anchors.right: session.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 110)
                                elide: Text.ElideRight
                                text: Quickshell.env("USER") || ""
                                color: Style.text
                                font.pixelSize: 14
                            }
                            ClippingRectangle {
                                width: 32
                                height: 32
                                radius: 16
                                color: Style.hover
                                Text {
                                    anchors.centerIn: parent
                                    text: (Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                                    color: Style.accent
                                    font.pixelSize: 15
                                }
                                Image {
                                    anchors.fill: parent
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(64, 64)
                                    source: "file://" + (hub.shell.settings.launcher.face || "~/.face.icon").replace(/^~/, Quickshell.env("HOME"))
                                }
                            }
                        }
                        SessionButtons {
                            id: session
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            service: hub
                        }
                    }
                }
            }
        }
    }
}
