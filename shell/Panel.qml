import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import QtQuick.Shapes
import "ui"
import "js/Dock.js" as Dock
import "js/Usage.js" as Usage

PanelWindow {
    id: panel
    property var shell
    readonly property var options: shell.settings.panel
    readonly property bool top: options.position === "top"
    readonly property var space: shell.workspaces[screen.name]

    anchors { left: true; right: true; top: panel.top; bottom: !panel.top }
    // панель прижата ближе к краю экрана, чтобы между ней и окнами оставался просвет
    readonly property int edge: 3
    readonly property int gap: 6
    // заполненная панель прижата к краям экрана
    readonly property bool filled: options.mode === "solid"
    readonly property real alpha: (options.opacity ?? 100) / 100
    WlrLayershell.namespace: "arven-panel"
    margins { left: filled ? 0 : 8; right: filled ? 0 : 8; top: panel.top && !filled ? edge : 0; bottom: !panel.top && !filled ? edge : 0 }
    implicitHeight: options.height
    // Wayfire сам добавляет к этой зоне отступ от края
    exclusiveZone: options.height + (filled ? 0 : gap)
    color: "transparent"
    // клавиатура нужна панели только для пароля Wi-Fi
    property bool typing: false
    WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // solid — одна полоса; center — «Пуск» и док переезжают в середину; islands — три острова
    readonly property string mode: options.mode
    function list(text) { return text.split(" ").filter(name => name) }
    readonly property var names: {
        let left = list(options.left), center = list(options.center), right = list(options.right)
        if (mode === "center") {
            const moved = name => name === "launcher" || name === "dock"
            const taken = left.concat(right).filter(moved)
            left = left.filter(name => !moved(name))
            right = right.filter(name => !moved(name))
            center = taken.concat(center)
        }
        // "dock" и "windows" теперь один модуль: второй не нужен
        if (left.concat(center, right).includes("dock")) {
            const keep = name => name !== "windows"
            left = left.filter(keep); center = center.filter(keep); right = right.filter(keep)
        }
        return { left: left.join(" "), center: center.join(" "), right: right.join(" ") }
    }

    // Виджеты в настройках перечислены через пробел: так задаются состав и порядок.
    function widgets(text) {
        const known = { launcher: launcher, workspaces: spaces, windows: apps, dock: apps, clock: clock,
                        tray: tray, layout: keyboard, volume: volume, wifi: wifi, bluetooth: bluetooth, battery: battery,
                        settings: settingsButton, power: power, media: media, usage: usage }
        return text.split(" ").filter(name => known[name]).map(name => known[name])
    }

    // место в правом углу под полоску «показать рабочий стол»
    readonly property int corner: 16

    // высота капсул внутри панели
    readonly property int chip: options.height - 8
    // на прозрачной панели плотные капсулы выглядят пятнами, поэтому они прозрачнее самой панели
    function glass(color) { return Qt.alpha(color, alpha < 1 ? color.a * alpha * 0.7 : color.a) }

    // общая капсула MD3: слой состояния и смена формы при нажатии
    component Pill: Rectangle {
        id: pill
        default property alias content: holder.data
        property bool active: false
        property color base: Style.card
        readonly property color ink: active ? Style.onAccent : Style.text
        readonly property alias containsMouse: area.containsMouse
        signal clicked(var mouse)
        signal wheel(var wheel)
        signal pressAt(var mouse)
        signal dragTo(var mouse)
        signal releaseAt(var mouse)

        implicitWidth: panel.chip
        implicitHeight: panel.chip
        radius: area.pressed ? 10 : height / 2
        color: active ? Style.accent : panel.glass(base)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: pill.ink
            opacity: area.pressed ? 0.12 : area.containsMouse ? 0.08 : 0
        }
        Item { id: holder; anchors.fill: parent }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: mouse => pill.clicked(mouse)
            onWheel: wheel => pill.wheel(wheel)
            onPressed: mouse => pill.pressAt(mouse)
            onPositionChanged: mouse => { if (area.pressed) pill.dragTo(mouse) }
            onReleased: mouse => pill.releaseAt(mouse)
            onCanceled: pill.releaseAt(null)
        }
    }

    component Label: Text {
        anchors.centerIn: parent
        font.pixelSize: 14
        font.weight: Font.Medium
    }

    component Section: RowLayout {
        id: section
        property var items
        spacing: 6
        Repeater {
            model: section.items
            Loader {
                required property var modelData
                sourceComponent: modelData
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    component Island: Rectangle {
        property Item inner
        visible: panel.mode === "islands" && inner.width > 0
        width: inner.width + 8
        height: panel.options.height
        radius: height / 2
        color: Qt.alpha(Style.bg, panel.alpha)
        border.width: 1
        border.color: Style.line
    }

    Rectangle {
        anchors.fill: parent
        visible: panel.mode !== "islands"
        radius: panel.filled ? 0 : height / 2
        color: Qt.alpha(Style.bg, panel.alpha)
        border.width: panel.filled ? 0 : 1
        border.color: Style.line
    }
    Island { inner: leftSide; x: 0 }
    Island { inner: middle; anchors.horizontalCenter: parent.horizontalCenter }
    Island { inner: rightSide; anchors.right: parent.right; anchors.rightMargin: panel.corner }

    Section {
        id: leftSide
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        items: panel.widgets(panel.names.left)
    }
    Section {
        id: middle
        anchors.centerIn: parent
        items: panel.widgets(panel.names.center)
    }
    Section {
        id: rightSide
        anchors.right: parent.right
        anchors.rightMargin: 4 + panel.corner
        anchors.verticalCenter: parent.verticalCenter
        items: panel.widgets(panel.names.right)
    }

    // гирлянда лежит поверх капсул, но мышь не перехватывает; на островах — своя на каждом
    Repeater {
        model: !Season.garland ? [] : panel.mode === "islands" ? [leftSide, middle, rightSide] : [null]
        Garland {
            required property var modelData
            x: !modelData ? (panel.filled ? 0 : 16) : modelData === leftSide ? 16
               : modelData === middle ? (panel.width - width) / 2 : panel.width - width - 16 - panel.corner
            width: modelData ? Math.max(0, modelData.width - 24) : panel.width - 2 * x
            visible: width > 0
        }
    }

    // «свернуть всё», как в Windows: полоска в самом углу, повторный щелчок возвращает окна
    MouseArea {
        id: peek
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: panel.corner
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (panel.space)
            Quickshell.execDetached([panel.shell.root + "/bin/arven-workspaces", "desktop", String(panel.space.id)])

        Rectangle {
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: peek.containsMouse ? 6 : 4
            height: peek.pressed ? panel.chip * 0.4 : peek.containsMouse ? panel.chip * 0.75 : panel.chip * 0.55
            radius: width / 2
            color: peek.containsMouse ? Style.accent : Style.muted
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 150 } }
        }
    }

    // закреплённые программы
    Component {
        id: apps
        Item {
            implicitWidth: row.implicitWidth
            implicitHeight: row.implicitHeight
            Row {
                id: row
                spacing: 4
                property string dragKey: ""
                property var dropAt: null
                // сначала закреплённые, потом остальные открытые; одна программа — один значок
                readonly property var items: Dock.items(panel.options.pinned, Array.from(ToplevelManager.toplevels.values),
                                                       name => DesktopEntries.heuristicLookup(name))
                function pinnedSlots() {
                    const list = []
                    for (let i = 0; i < row.children.length; i++) {
                        const child = row.children[i]
                        if (child.isPinnedItem) list.push({ pinned: true, pinId: child.pinId, x: child.x, width: child.width })
                    }
                    return list
                }
                function updateDrop(x) {
                    dropAt = Dock.nearest(pinnedSlots(), x)
                }
                function finishDrag(key) {
                    if (dropAt && dropAt.key !== key && key !== "") {
                        const next = Dock.reorder(panel.shell.settings.panel.pinned, key, dropAt.key, dropAt.after)
                        panel.shell.save(s => { s.panel.pinned = next })
                    }
                    dropAt = null
                    dragKey = ""
                }
                Repeater {
                    model: row.items
                    Pill {
                        id: task
                        required property var modelData
                        readonly property var windows: modelData.windows
                        readonly property bool focused: windows.some(window => window.activated)
                        readonly property bool isPinnedItem: modelData.pinned === true
                        readonly property string pinId: modelData.pinId || modelData.key || ""
                        readonly property var pinInfo: ({ heading: Dock.tooltip(modelData).heading, details: Dock.tooltip(modelData).details })
                        property bool dragMoved: false
                        property real pressX: 0
                        implicitWidth: focused ? panel.chip + 16 : panel.chip
                        base: focused ? Style.soft : "transparent"
                        onPressAt: mouse => { if (mouse && mouse.button === Qt.LeftButton) { dragMoved = false; pressX = mouse.x } }
                        onDragTo: mouse => {
                            if (!isPinnedItem || !mouse || mouse.buttons !== Qt.LeftButton) return
                            if (!dragMoved && Math.abs(mouse.x - pressX) < 8) return
                            if (!dragMoved) { dragMoved = true; row.dragKey = pinId; tipTimer.stop(); tip.open = false }
                            if (row.dragKey === pinId)
                                row.updateDrop(task.mapToItem(row, mouse.x, mouse.y).x)
                        }
                        onReleaseAt: mouse => {
                            if (!dragMoved) return
                            if (mouse) row.finishDrag(pinId)
                            else { dragMoved = false; row.dropAt = null; row.dragKey = "" }
                        }
                        onContainsMouseChanged: {
                            if (containsMouse) tipTimer.restart()
                            else { tipTimer.stop(); tip.open = false }
                        }
                        onClicked: mouse => {
                            if (dragMoved) { dragMoved = false; return }
                            tipTimer.stop(); tip.open = false
                            if (mouse.button === Qt.RightButton) { panel.shell.toggleMenu(task); return }
                            const at = windows.findIndex(window => window.activated)
                            if (mouse.button === Qt.MiddleButton) {
                                if (windows.length) windows[Math.max(0, at)].close()
                            } else if (mouse.button !== Qt.LeftButton) return
                            else if (!windows.length) modelData.entry.execute()
                            else if (at >= 0 && windows.length === 1) windows[0].minimized = true
                            else {
                                const next = windows[(at + 1) % windows.length]
                                next.minimized = false
                                next.activate()
                            }
                        }
                        opacity: row.dragKey === pinId ? 0.55 : 1
                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 20
                            source: Quickshell.iconPath(task.modelData.entry ? task.modelData.entry.icon : task.modelData.key,
                                                        "application-x-executable")
                        }
                        Row {
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
                            spacing: 2
                            Repeater {
                                model: Math.min(task.windows.length, 3)
                                Rectangle {
                                    width: task.focused && task.windows.length === 1 ? 14 : 4
                                    height: 3
                                    radius: 2
                                    color: task.focused ? Style.accent : Style.muted
                                }
                            }
                        }
                        Timer { id: tipTimer; interval: 450; onTriggered: tip.open = true }
                        AppTip {
                            id: tip
                            owner: task
                            below: panel.top
                            heading: task.pinInfo.heading
                            details: task.pinInfo.details
                        }
                        AppMenu {
                            shell: panel.shell
                            owner: task
                            entry: task.modelData.entry || null
                            windows: task.windows
                            pinKey: task.pinId
                            pinned: task.isPinnedItem
                            below: panel.top
                            open: panel.shell.openMenu === task
                            onDismissed: panel.shell.closeMenu(task)
                        }
                    }
                }
            }
            Rectangle {
                visible: row.dragKey !== "" && row.dropAt !== null
                x: row.dropAt ? (row.dropAt.after ? row.dropAt.x + row.dropAt.width + 1 : row.dropAt.x - 2) : 0
                y: 4
                width: 3
                height: parent.height - 8
                radius: 2
                color: Style.accent
                z: 10
            }
        }
    }

    Component {
        id: launcher
        // растёт и переливается; форма не меняется, чтобы не упираться в края панели
        Item {
            id: start
            readonly property bool open: panel.shell.launcherOpen
            readonly property bool lit: open || startArea.containsMouse
            implicitWidth: panel.chip + 16
            implicitHeight: panel.chip

            Rectangle {
                id: body
                property real phase: 0.2
                anchors.centerIn: parent
                width: parent.width - 8
                height: parent.height - 4
                radius: height / 2
                scale: startArea.pressed ? 0.95 : start.lit ? 1.1 : 1
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: start.lit ? Style.accent : Style.soft }
                    GradientStop { position: body.phase; color: start.lit ? Qt.lighter(Style.accent, 1.35) : Style.soft }
                    GradientStop { position: 1; color: start.lit ? Qt.darker(Style.accent, 1.15) : Style.soft }
                }
                SequentialAnimation on phase {
                    running: start.lit && panel.shell.settings.animations.enabled
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.85; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.15; duration: 900; easing.type: Easing.InOutSine }
                }

                // логотип: при наведении шевроны расходятся, при открытом «Пуске» смотрят вниз
                Shape {
                    id: logo
                    property real spread: start.lit ? 1.5 : 0
                    anchors.centerIn: parent
                    width: 18
                    height: 16
                    rotation: start.open ? 180 : 0
                    preferredRendererType: Shape.CurveRenderer
                    Behavior on spread { NumberAnimation { duration: 180 } }
                    Behavior on rotation { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                    ShapePath {
                        strokeColor: start.lit ? Style.onAccent : Style.text
                        strokeWidth: 2.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 2; startY: 8 - logo.spread
                        PathLine { x: 9; y: 2 - logo.spread }
                        PathLine { x: 16; y: 8 - logo.spread }
                        PathMove { x: 5; y: 13 + logo.spread }
                        PathLine { x: 9; y: 9.5 + logo.spread }
                        PathLine { x: 13; y: 13 + logo.spread }
                    }
                }
            }
            MouseArea {
                id: startArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.shell.openLauncher()
            }
        }
    }

    Component {
        id: spaces
        // только занятые столы и текущий: точки, а активный — таблетка
        Row {
            Repeater {
                model: panel.space ? panel.space.count : 0
                Item {
                    id: slot
                    required property int index
                    readonly property bool current: panel.space !== undefined && panel.space.current === index
                    readonly property bool shown: current || (panel.space !== undefined
                                                             && panel.space.windows.some(view => view.space === index))
                    width: shown ? dot.width + 6 : 0
                    height: 16
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                    Rectangle {
                        id: dot
                        anchors.centerIn: parent
                        width: slot.current ? 28 : 10
                        height: 10
                        radius: 5
                        color: slot.current ? Style.accent : spaceArea.containsMouse ? Style.text : Style.muted
                        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 260 } }
                    }
                    MouseArea {
                        id: spaceArea
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        onClicked: Quickshell.execDetached([panel.shell.root + "/bin/arven-workspaces", "go",
                                                            String(panel.space.id), String(slot.index)])
                    }
                }
            }
        }
    }

    Component {
        id: clock
        // время в акцентной капсуле, дата рядом; щелчок открывает календарь
        Pill {
            id: clockChip
            readonly property bool open: panel.shell.openMenu === clockChip
            implicitWidth: line.implicitWidth + 16
            base: Style.card
            onClicked: mouse => { if (mouse.button === Qt.LeftButton) panel.shell.toggleMenu(clockChip) }
            Row {
                id: line
                x: 3
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    width: hours.implicitWidth + 20
                    height: panel.chip - 6
                    radius: height / 2
                    color: Style.accent
                    Label { id: hours; text: Qt.formatDateTime(time.date, "HH:mm"); color: Style.onAccent; font.weight: Font.Bold }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(time.date, "ddd, d MMM")
                    color: Style.text
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
            SystemClock { id: time; precision: SystemClock.Minutes }
            PanelPopup {
                owner: clockChip
                below: panel.top
                open: clockChip.open
                onDismissed: panel.shell.closeMenu(clockChip)
                body: Component {
                    CalendarMenu { shell: panel.shell; onCloseRequested: panel.shell.closeMenu(clockChip) }
                }
            }
        }
    }

    Component {
        id: tray
        Rectangle {
            visible: icons.width > 0
            implicitWidth: icons.width + 20
            implicitHeight: panel.chip
            radius: height / 2
            color: panel.glass(Style.card)
            Row {
                id: icons
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: SystemTray.items
                    MouseArea {
                        id: item
                        required property var modelData
                        width: 22
                        height: 22
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton || modelData.onlyMenu) {
                                const point = item.mapToItem(null, 0, 0)
                                modelData.display(panel, point.x, point.y)
                            } else modelData.activate()
                        }
                        IconImage { anchors.centerIn: parent; implicitSize: 18; source: item.modelData.icon }
                    }
                }
            }
        }
    }

    // раскладка: значок клавиатуры и код; щелчок переключает на следующую
    Component {
        id: keyboard
        Pill {
            id: keys
            property int current: -1
            readonly property var layouts: String(panel.shell.settings.keyboard.layouts).split(",").map(code => code.trim())
            readonly property string code: layouts[current] === "us" ? "en" : (current < 0 ? "??" : layouts[current] || "??")
            implicitWidth: line.width + 24
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton)
                    Quickshell.execDetached([panel.shell.root + "/bin/arven-keyboard", "set", String((Math.max(0, current) + 1) % layouts.length)])
            }
            Process {
                running: true
                command: [panel.shell.root + "/bin/arven-keyboard", "watch"]
                stdout: SplitParser { onRead: data => keys.current = Number(data) }
            }
            Row {
                id: line
                anchors.centerIn: parent
                spacing: 6
                Shape {
                    width: 18
                    height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Style.text
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: "M1 1h16v12H1zM4 4.500h.01M7.500 4.500h.01M11 4.500h.01M14 4.500h.01M4 7.500h.01M14 7.500h.01M6 10h6" }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: keys.code
                    color: Style.text
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
            }
        }
    }

    Component {
        id: volume
        // кольцо громкости; щелчок: меню, правый или средний: выключить звук, колесо: громкость
        Pill {
            id: chip
            readonly property var sink: Pipewire.defaultAudioSink
            readonly property var audio: sink ? sink.audio : null
            readonly property bool muted: !audio || audio.muted
            readonly property real level: audio ? Math.min(1, audio.volume) : 0
            readonly property bool open: panel.shell.openMenu === chip
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton) panel.shell.toggleMenu(chip)
                else if (audio) audio.muted = !audio.muted
            }
            onWheel: wheel => {
                if (audio) audio.volume = Math.max(0, Math.min(1, audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
            }
            PwObjectTracker { objects: [chip.sink] }
            Shape {
                anchors.centerIn: parent
                width: 28
                height: 28
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Style.line; strokeWidth: 3; fillColor: "transparent"
                    PathAngleArc { centerX: 14; centerY: 14; radiusX: 12; radiusY: 12; startAngle: -90; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: chip.muted ? "transparent" : Style.accent; strokeWidth: 3; fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 14; centerY: 14; radiusX: 12; radiusY: 12; startAngle: -90; sweepAngle: 360 * chip.level }
                }
                // динамик
                ShapePath {
                    strokeColor: "transparent"; fillColor: chip.muted ? Style.muted : Style.text
                    PathSvg { path: "M8 11.5h3l4-3.500v12l-4-3.500h-3z" }
                }
                // волна или крестик
                ShapePath {
                    strokeColor: chip.muted ? Style.muted : Style.text; strokeWidth: 1.5; fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathSvg { path: chip.muted ? "M17 12l4 4M21 12l-4 4" : "M17.500 11q2.500 3 0 6" }
                }
            }
            // красная пометка: кто-то слушает микрофон или смотрит в камеру
            Rectangle {
                visible: panel.shell.privacy.busy
                anchors { right: parent.right; top: parent.top }
                width: 10
                height: 10
                radius: 5
                color: Style.danger
                border.width: 2
                border.color: Style.bg
            }
            PanelPopup {
                owner: chip
                below: panel.top
                open: chip.open
                onDismissed: panel.shell.closeMenu(chip)
                body: Component {
                    SoundMenu { shell: panel.shell; privacy: panel.shell.privacy; onCloseRequested: panel.shell.closeMenu(chip) }
                }
            }
        }
    }

    Component {
        id: wifi
        Pill {
            id: link
            readonly property bool open: panel.shell.openMenu === link
            readonly property var net: panel.shell.network
            readonly property bool cable: net.wired !== null && net.wired.state.startsWith("connected")
            active: open
            onClicked: mouse => { if (mouse.button === Qt.LeftButton) panel.shell.toggleMenu(link) }
            onOpenChanged: panel.typing = open
            Component.onDestruction: if (open) panel.typing = false
            Glyph {
                anchors.centerIn: parent
                color: link.open ? Style.onAccent : link.net.online ? Style.text : Style.muted
                path: link.cable ? "M9 3h6v6H9zM3 15h6v6H3zM15 15h6v6h-6zM12 9v3M6 15v-3h12v3"
                    : !link.net.powered ? "M3 9q9-8 18 0M6 13q6-5 12 0M9.500 16.500q2.500-2 5 0M12 20h.01M4 3l16 18"
                    : "M3 9q9-8 18 0M6 13q6-5 12 0M9.500 16.500q2.500-2 5 0M12 20h.01"
            }
            PanelPopup {
                owner: link
                below: panel.top
                open: link.open
                onDismissed: panel.shell.closeMenu(link)
                body: Component {
                    WifiMenu { shell: panel.shell; net: link.net; onCloseRequested: panel.shell.closeMenu(link) }
                }
            }
        }
    }

    Component {
        id: bluetooth
        Pill {
            id: blue
            readonly property bool open: panel.shell.openMenu === blue
            readonly property var adapter: Bluetooth.defaultAdapter
            readonly property bool on: adapter !== null && adapter.enabled
            readonly property bool linked: on && adapter.devices.values.some(device => device.connected)
            active: open
            onClicked: mouse => { if (mouse.button === Qt.LeftButton) panel.shell.toggleMenu(blue) }
            Glyph {
                anchors.centerIn: parent
                color: blue.open ? Style.onAccent : blue.linked ? Style.accent : blue.on ? Style.text : Style.muted
                path: blue.on ? "M7 7l10 10-5 4V3l5 4L7 17" : "M7 7l10 10-5 4V3l5 4L7 17M4 3l16 18"
            }
            PanelPopup {
                owner: blue
                below: panel.top
                open: blue.open
                onDismissed: panel.shell.closeMenu(blue)
                body: Component {
                    BluetoothMenu { shell: panel.shell; onCloseRequested: panel.shell.closeMenu(blue) }
                }
            }
        }
    }

    Component {
        id: battery
        // батарейка с жидкостью: волна бежит вправо при зарядке и влево при разрядке
        Item {
            id: cell
            readonly property var device: UPower.displayDevice
            readonly property bool present: device !== null && device.isLaptopBattery
            readonly property real level: present ? device.percentage : 0
            readonly property bool charging: present && device.state === UPowerDeviceState.Charging
            readonly property bool full: present && !UPower.onBattery && level >= 0.99
            property real phase: 0
            // край жидкости: волна высотой 12 точек
            readonly property string liquid: {
                let path = "M3 3"
                for (let y = 3; y <= 15; y++) {
                    const x = Math.max(3, Math.min(28, 3 + 25 * level + 1.5 * Math.sin(y / 2 + phase)))
                    path += " L" + x.toFixed(2) + " " + y
                }
                return path + " L3 15 Z"
            }
            visible: present
            implicitWidth: 36
            implicitHeight: panel.chip

            Timer {
                interval: 60
                repeat: true
                running: cell.present && !cell.full && panel.shell.settings.animations.enabled
                onTriggered: cell.phase += cell.charging ? -0.3 : 0.3
            }
            Item {
                anchors.centerIn: parent
                width: 34
                height: 18
                Rectangle {
                    x: 0; y: 0; width: 31; height: 18; radius: 5
                    color: "transparent"
                    border.width: 2
                    border.color: Style.text
                }
                Rectangle { x: 32; y: 6; width: 2; height: 6; radius: 1; color: Style.text }
                Shape {
                    anchors.fill: parent
                    visible: !cell.full
                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: cell.level < 0.15 && !cell.charging ? Style.danger : Style.accent
                        PathSvg { path: cell.liquid }
                    }
                }
            }
        }
    }

    Component {
        id: settingsButton
        Pill {
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton)
                    Quickshell.execDetached(["quickshell", "-p", panel.shell.root + "/settings-ui"])
            }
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
        }
    }

    Component {
        id: power
        // меню открывается над кнопкой (или под ней, если панель сверху)
        Pill {
            id: toggle
            readonly property bool open: panel.shell.openMenu === toggle
            active: open
            onClicked: mouse => { if (mouse.button === Qt.LeftButton) panel.shell.toggleMenu(toggle) }
            Image {
                anchors.centerIn: parent
                source: "file://" + panel.shell.root + "/assets/icons/poweroff.svg"
                sourceSize: Qt.size(18, 18)
            }
            PopupWindow {
                anchor.item: toggle
                anchor.edges: (panel.top ? Edges.Bottom : Edges.Top) | Edges.Right
                anchor.gravity: (panel.top ? Edges.Bottom : Edges.Top) | Edges.Left
                visible: toggle.open
                grabFocus: true
                onVisibleChanged: if (!visible) panel.shell.closeMenu(toggle)
                implicitWidth: 180
                implicitHeight: list.implicitHeight + 28
                color: "transparent"

                Rectangle {
                    anchors { fill: parent; topMargin: 6; bottomMargin: 6 }
                    radius: 20
                    color: Style.bg
                    border.width: 1
                    border.color: Style.line
                    Column {
                        id: list
                        anchors.centerIn: parent
                        spacing: 2
                        Repeater {
                            model: [
                                { text: "Выйти", command: ["pkill", "-x", "wayfire"] },
                                { text: "Перезагрузить", command: ["systemctl", "reboot"] },
                                { text: "Выключить", command: ["systemctl", "poweroff"] }
                            ]
                            Pill {
                                id: action
                                required property var modelData
                                implicitWidth: 164
                                implicitHeight: 40
                                base: "transparent"
                                onClicked: mouse => {
                                    if (mouse.button !== Qt.LeftButton) return
                                    panel.shell.closeMenu(toggle)
                                    Quickshell.execDetached(action.modelData.command)
                                }
                                Label { text: action.modelData.text; color: Style.text }
                            }
                        }
                    }
                }
            }
        }
    }

    // мини-плеер: что играет, щелчок — пауза/играть, правая кнопка — следующий трек, колесо — треки
    Component {
        id: media
        Pill {
            id: playerChip
            readonly property var list: Mpris.players.values
            readonly property var player: list.find(item => item.isPlaying) || list[0] || null
            visible: player !== null
            implicitWidth: player === null ? 0 : 210
            onClicked: mouse => {
                if (!player) return
                if (mouse.button === Qt.LeftButton) player.togglePlaying()
                else if (mouse.button === Qt.RightButton) player.next()
            }
            onWheel: wheel => {
                if (!player) return
                if (wheel.angleDelta.y > 0) player.previous()
                else player.next()
            }
            Label {
                width: parent.width - 20
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: player ? (player.isPlaying ? "⏸ " : "▶ ") + (player.trackTitle || player.identity || "Плеер") : ""
            }
        }
    }

    // загрузка процессора и памяти
    Component {
        id: usage
        Pill {
            id: usageChip
            property var previous: null
            property int cpu: 0
            property int mem: 0
            implicitWidth: 124
            Label {
                text: "ЦП " + usageChip.cpu + "% · ОЗУ " + usageChip.mem + "%"
                font.pixelSize: 12
            }
            Timer {
                interval: 2000
                running: true
                repeat: true
                triggeredOnStart: true
                onTriggered: usageProc.running = true
            }
            Process {
                id: usageProc
                command: ["sh", "-c", "head -n1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const stat = Usage.parseStat(text)
                        if (stat.totalMem > 0) usageChip.mem = Usage.memory(stat)
                        if (usageChip.previous) usageChip.cpu = Usage.cpu(usageChip.previous, stat)
                        usageChip.previous = stat
                    }
                }
            }
        }
    }

}
