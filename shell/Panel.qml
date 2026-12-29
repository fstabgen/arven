import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import QtQuick.Shapes
import "ui"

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
    margins { left: 8; right: 8; top: panel.top ? edge : 0; bottom: panel.top ? 0 : edge }
    implicitHeight: options.height
    // Wayfire сам добавляет к этой зоне отступ от края
    exclusiveZone: options.height + gap
    color: "transparent"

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
                        tray: tray, volume: volume, battery: battery, settings: settingsButton, power: power }
        return text.split(" ").filter(name => known[name]).map(name => known[name])
    }

    // высота капсул внутри панели
    readonly property int chip: options.height - 8

    // общая капсула MD3: слой состояния и смена формы при нажатии
    component Pill: Rectangle {
        id: pill
        default property alias content: holder.data
        property bool active: false
        property color base: Style.card
        readonly property color ink: active ? Style.onAccent : Style.text
        signal clicked(var mouse)
        signal wheel(var wheel)

        implicitWidth: panel.chip
        implicitHeight: panel.chip
        radius: area.pressed ? 10 : height / 2
        color: active ? Style.accent : base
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
        color: Style.bg
        border.width: 1
        border.color: Style.line
    }

    Rectangle {
        anchors.fill: parent
        visible: panel.mode !== "islands"
        radius: height / 2
        color: Style.bg
        border.width: 1
        border.color: Style.line
    }
    Island { inner: leftSide; x: 0 }
    Island { inner: middle; anchors.horizontalCenter: parent.horizontalCenter }
    Island { inner: rightSide; anchors.right: parent.right }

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
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        items: panel.widgets(panel.names.right)
    }

    // закреплённые программы
    Component {
        id: apps
        Row {
            id: row
            spacing: 4
            // сначала закреплённые, потом остальные открытые; одна программа — один значок
            readonly property var items: {
                const found = [], byKey = {}
                function add(id) {
                    const entry = DesktopEntries.heuristicLookup(id)
                    const key = entry ? entry.id : id
                    if (!byKey[key]) {
                        byKey[key] = { id: id, entry: entry, windows: [] }
                        found.push(byKey[key])
                    }
                    return byKey[key]
                }
                for (const id of panel.options.pinned) add(id)
                for (const window of ToplevelManager.toplevels.values) add(window.appId).windows.push(window)
                return found.filter(item => item.entry || item.windows.length)
            }
            Repeater {
                model: row.items
                Pill {
                    id: task
                    required property var modelData
                    readonly property var windows: modelData.windows
                    readonly property bool focused: windows.some(window => window.activated)
                    implicitWidth: focused ? panel.chip + 16 : panel.chip
                    base: focused ? Style.soft : "transparent"
                    onClicked: mouse => {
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
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 20
                        source: Quickshell.iconPath(task.modelData.entry ? task.modelData.entry.icon : task.modelData.id,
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
                }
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
            spacing: 6
            Repeater {
                model: {
                    const space = panel.space, list = []
                    for (let i = 0; space && i < space.count; i++)
                        if (i === space.current || space.windows.some(view => view.space === i)) list.push(i)
                    return list
                }
                Rectangle {
                    id: dot
                    required property int modelData
                    readonly property bool current: panel.space !== undefined && panel.space.current === modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: current ? 28 : 10
                    height: 10
                    radius: 5
                    color: current ? Style.accent : spaceArea.containsMouse ? Style.text : Style.muted
                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    MouseArea {
                        id: spaceArea
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        onClicked: Quickshell.execDetached([panel.shell.root + "/bin/arven-workspaces", "go",
                                                            String(panel.space.id), String(dot.modelData)])
                    }
                }
            }
        }
    }

    Component {
        id: clock
        // время в акцентной капсуле, дата рядом
        Rectangle {
            implicitWidth: line.implicitWidth + 16
            implicitHeight: panel.chip
            radius: height / 2
            color: Style.card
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
        }
    }

    Component {
        id: tray
        Rectangle {
            visible: icons.width > 0
            implicitWidth: icons.width + 20
            implicitHeight: panel.chip
            radius: height / 2
            color: Style.card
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

    Component {
        id: volume
        // кольцо громкости; щелчок: выключить звук, колесо: громкость
        Pill {
            id: chip
            readonly property var sink: Pipewire.defaultAudioSink
            readonly property var audio: sink ? sink.audio : null
            readonly property bool muted: !audio || audio.muted
            readonly property real level: audio ? Math.min(1, audio.volume) : 0
            onClicked: mouse => { if (mouse.button === Qt.LeftButton && audio) audio.muted = !audio.muted }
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
            readonly property bool full: present && (device.state === UPowerDeviceState.FullyCharged
                                                     || (!UPower.onBattery && level >= 0.99))
            property real phase: 0
            visible: present
            implicitWidth: 36
            implicitHeight: panel.chip
            onLevelChanged: picture.requestPaint()
            onFullChanged: picture.requestPaint()

            Timer {
                interval: 60
                repeat: true
                running: cell.present && !cell.full && panel.shell.settings.animations.enabled
                onTriggered: { cell.phase += cell.charging ? -0.3 : 0.3; picture.requestPaint() }
            }
            Canvas {
                id: picture
                anchors.centerIn: parent
                width: 34
                height: 18
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    c.fillStyle = c.strokeStyle = Style.text
                    c.lineWidth = 1.5
                    c.beginPath()
                    c.roundedRect(1, 1, 29, 16, 5, 5)
                    c.stroke()
                    c.fillRect(31.5, 6, 2.5, 6)
                    if (cell.full) return
                    c.beginPath()
                    c.roundedRect(3, 3, 25, 12, 3, 3)
                    c.clip()
                    const edge = 3 + 25 * cell.level
                    c.fillStyle = cell.level < 0.15 && !cell.charging ? Style.danger : Style.accent
                    c.beginPath()
                    c.moveTo(3, 3)
                    for (let y = 3; y <= 15; y++) c.lineTo(edge + 1.5 * Math.sin(y / 2 + cell.phase), y)
                    c.lineTo(3, 15)
                    c.fill()
                }
                Connections {
                    target: Style
                    function onAccentChanged() { picture.requestPaint() }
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
            Image {
                anchors.centerIn: parent
                source: "file://" + panel.shell.root + "/assets/icons/settings.svg"
                sourceSize: Qt.size(18, 18)
            }
        }
    }

    Component {
        id: power
        // меню открывается над кнопкой (или под ней, если панель сверху)
        Pill {
            id: toggle
            property bool open: false
            active: open
            onClicked: mouse => { if (mouse.button === Qt.LeftButton) open = !open }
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
                onVisibleChanged: if (!visible) toggle.open = false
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
                                    toggle.open = false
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

}
