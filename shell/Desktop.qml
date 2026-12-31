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
    property int size: 1              // 0 мелкие, 1 средние, 2 крупные
    property bool hidden: false
    // размер сетки заполняет окно стола
    property int cols: 12
    property int rows: 7
    readonly property var shown: Desk.fit(items, cols, rows)
    readonly property int cellW: [84, 100, 124][size]
    readonly property int cellH: cellW + 8
    readonly property int icon: [36, 48, 64][size]

    function save() {
        store.setText(JSON.stringify({ size: size, hidden: hidden, items: items }, null, 2))
    }
    function change(next) { items = next; save() }
    // из «Пуска»: x и y — точка на экране; без них кладём на свободное место
    function add(id, x, y) {
        const cell = x === undefined ? null : cellAt(x, y)
        hidden = false
        change(Desk.add(shown, id, cell ? cell.col : undefined, cell ? cell.row : undefined, cols, rows))
    }

    readonly property var panel: shell && shell.settings ? shell.settings.panel : null
    readonly property bool docked: panel !== null && panel.mode === "dock"
    readonly property int above: panel && !docked && panel.position === "top" ? panel.height + 16 : 12
    readonly property int below: !panel ? 64 : docked ? shell.dockHeight + 16 : panel.position === "top" ? 12 : panel.height + 16
    function cellAt(x, y) { return { col: Math.floor((x - 12) / cellW), row: Math.floor((y - above) / cellH) } }

    function entry(id) { return DesktopEntries.heuristicLookup(id) }
    function name(id) { const found = entry(id); return found ? found.name : id }
    function picture(id) { const found = entry(id); return Quickshell.iconPath(found ? found.icon : id, "application-x-executable") }
    function launch(id) {
        const found = entry(id)
        if (!found) return
        if (found.runInTerminal)
            Quickshell.execDetached(["sh", "-c", shell.settings.apps.terminal + ' -e "$@"', "sh"].concat(Array.from(found.command)))
        else found.execute()
    }

    FileView {
        id: store
        path: desk.shell.configDir + "/desktop.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const saved = JSON.parse(text())
                desk.items = saved.items
                desk.size = Math.max(0, Math.min(2, saved.size ?? 1))
                desk.hidden = saved.hidden === true
            } catch (error) { console.warn(error) }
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
            // клавиатура нужна только чтобы переименовать папку
            WlrLayershell.keyboardFocus: renaming >= 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            property int selected: -1
            property int opened: -1          // раскрытая папка
            property int renaming: -1
            property var menu: null          // { x, y, actions: [{ text, run }] }
            readonly property var folder: opened >= 0 && desk.shown[opened] && desk.shown[opened].apps ? desk.shown[opened] : null

            function close() { menu = null; opened = -1; selected = -1; renaming = -1 }
            function showMenu(x, y, actions) { menu = { x: x, y: y, actions: actions } }
            Binding { target: desk; property: "cols"; value: Math.max(1, Math.floor((window.width - 24) / desk.cellW)) }
            Binding { target: desk; property: "rows"; value: Math.max(1, Math.floor((window.height - desk.above - desk.below) / desk.cellH)) }

            // пустое место: щелчок всё закрывает, правая кнопка открывает меню стола
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    window.close()
                    if (mouse.button !== Qt.RightButton) return
                    const sizes = ["Мелкие значки", "Средние значки", "Крупные значки"]
                        .map((text, i) => ({ text: (desk.size === i ? "• " : "") + text, run: () => { desk.size = i; desk.save() } }))
                    window.showMenu(mouse.x, mouse.y, sizes.concat([
                        { text: desk.hidden ? "Показать значки" : "Скрыть значки", run: () => { desk.hidden = !desk.hidden; desk.save() } },
                        { text: "Упорядочить", run: () => desk.change(Desk.tidy(desk.shown, desk.rows)) },
                        { text: "Вернуть стандартные", run: () => desk.change(Desk.defaults(desk.rows)) },
                        { text: "Настройки", run: () => Quickshell.execDetached(["quickshell", "-p", desk.shell.root + "/settings-ui"]) }
                    ]))
                }
            }

            Repeater {
                model: desk.hidden ? [] : desk.shown
                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool isFolder: modelData.apps !== undefined
                    readonly property real homeX: 12 + modelData.col * desk.cellW
                    readonly property real homeY: desk.above + modelData.row * desk.cellH
                    x: homeX
                    y: homeY
                    width: desk.cellW
                    height: desk.cellH
                    z: grab.drag.active ? 10 : 0
                    scale: grab.drag.active ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }

                    Rectangle {
                        anchors { fill: parent; margins: 3 }
                        radius: 20
                        color: window.selected === tile.index ? Qt.alpha(Style.accent, 0.28)
                             : grab.containsMouse ? Qt.alpha(Style.text, 0.1) : "transparent"
                    }
                    IconImage {
                        visible: !tile.isFolder
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 12
                        implicitSize: desk.icon
                        source: visible ? desk.picture(tile.modelData.id) : ""
                    }
                    Rectangle {      // мини-папка: первые четыре значка
                        visible: tile.isFolder
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 12
                        width: desk.icon
                        height: desk.icon
                        radius: width * 0.32
                        color: Qt.alpha(Style.card, 0.85)
                        Grid {
                            anchors.centerIn: parent
                            columns: 2
                            spacing: 2
                            Repeater {
                                model: tile.isFolder ? tile.modelData.apps.slice(0, 4) : []
                                IconImage {
                                    required property string modelData
                                    implicitSize: desk.icon * 0.36
                                    source: desk.picture(modelData)
                                }
                            }
                        }
                    }
                    Text {
                        visible: window.renaming !== tile.index
                        anchors { left: parent.left; right: parent.right; margins: 6 }
                        y: desk.icon + 18
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: tile.isFolder ? tile.modelData.folder : desk.name(tile.modelData.id)
                        color: "white"
                        style: Text.Outline
                        styleColor: "#80000000"
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: grab
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        drag.target: tile
                        drag.threshold: 10
                        property bool moved: false
                        onPressed: { moved = false; window.menu = null; window.selected = tile.index }
                        onPositionChanged: if (drag.active) { moved = true; window.opened = -1 }
                        onReleased: mouse => {
                            if (!moved) return
                            const cell = desk.cellAt(tile.x + tile.width / 2, tile.y + tile.height / 2)
                            const next = Desk.drop(desk.shown, tile.index, cell.col, cell.row, desk.cols, desk.rows)
                            window.selected = -1
                            tile.x = Qt.binding(() => tile.homeX)
                            tile.y = Qt.binding(() => tile.homeY)
                            desk.change(next)
                        }
                        onDoubleClicked: mouse => {
                            if (mouse.button === Qt.LeftButton && !tile.isFolder) desk.launch(tile.modelData.id)
                        }
                        onClicked: mouse => {
                            if (moved) return
                            if (mouse.button === Qt.LeftButton) {
                                if (tile.isFolder) window.opened = window.opened === tile.index ? -1 : tile.index
                                else window.opened = -1
                                return
                            }
                            const at = tile.mapToItem(null, mouse.x, mouse.y), i = tile.index
                            const remove = { text: "Убрать с рабочего стола", run: () => desk.change(desk.shown.filter((item, n) => n !== i)) }
                            window.showMenu(at.x, at.y, tile.isFolder ? [
                                { text: "Открыть", run: () => window.opened = i },
                                { text: "Переименовать", run: () => window.renaming = i },
                                { text: "Разобрать папку", run: () => desk.change(Desk.dissolve(desk.shown, i, desk.cols, desk.rows)) },
                                remove
                            ] : [{ text: "Открыть", run: () => desk.launch(tile.modelData.id) }, remove])
                        }
                    }

                    TextInput {
                        visible: window.renaming === tile.index
                        onVisibleChanged: if (visible) { text = tile.modelData.folder; forceActiveFocus(); selectAll() }
                        anchors { left: parent.left; right: parent.right; margins: 6 }
                        y: desk.icon + 18
                        horizontalAlignment: TextInput.AlignHCenter
                        maximumLength: 30
                        color: "white"
                        selectionColor: Style.accent
                        font.pixelSize: 12
                        Keys.onEscapePressed: window.renaming = -1
                        onAccepted: {
                            const next = JSON.parse(JSON.stringify(desk.shown))
                            next[tile.index].folder = text.trim() || "Папка"
                            window.renaming = -1
                            desk.change(next)
                        }
                    }
                }
            }

            // раскрытая папка: значки выливаются из маленькой в большое окошко рядом
            Loader {
                active: window.folder !== null && !desk.hidden
                sourceComponent: Rectangle {
                    id: flyout
                    readonly property var apps: window.folder ? window.folder.apps : []
                    readonly property int across: Math.min(3, Math.max(2, Math.ceil(Math.sqrt(apps.length))))
                    readonly property real fromX: 12 + (window.folder ? window.folder.col : 0) * desk.cellW
                    readonly property real fromY: desk.above + (window.folder ? window.folder.row : 0) * desk.cellH
                    readonly property bool leftSide: fromX + desk.cellW + width + 8 > window.width
                    property real pour: 0
                    NumberAnimation on pour { to: 1; duration: 320; easing.type: Easing.OutCubic }
                    width: across * desk.cellW + 24
                    height: Math.ceil(apps.length / across) * desk.cellH + 52
                    x: leftSide ? fromX - width - 8 : fromX + desk.cellW + 8
                    y: Math.max(8, Math.min(fromY, window.height - height - desk.below))
                    radius: 32
                    color: Qt.alpha(Style.bg, 0.96)
                    border.width: 1
                    border.color: Style.line
                    opacity: Math.min(1, pour * 2)
                    scale: 0.6 + 0.4 * pour
                    transformOrigin: leftSide ? Item.TopRight : Item.TopLeft
                    MouseArea { anchors.fill: parent; onClicked: window.menu = null }

                    Text {
                        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 14 }
                        text: window.folder ? window.folder.folder : ""
                        textFormat: Text.PlainText
                        color: Style.text
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }
                    Repeater {
                        model: flyout.apps
                        Item {
                            id: app
                            required property string modelData
                            required property int index
                            readonly property real homeX: 12 + (index % flyout.across) * desk.cellW
                            readonly property real homeY: 40 + Math.floor(index / flyout.across) * desk.cellH
                            // старт там, где лежит маленькая папка
                            x: homeX * flyout.pour + (flyout.fromX - flyout.x) * (1 - flyout.pour)
                            y: homeY * flyout.pour + (flyout.fromY - flyout.y) * (1 - flyout.pour)
                            width: desk.cellW
                            height: desk.cellH
                            z: out.drag.active ? 10 : 0

                            Rectangle {
                                anchors { fill: parent; margins: 3 }
                                radius: 20
                                color: out.containsMouse ? Qt.alpha(Style.text, 0.1) : "transparent"
                            }
                            IconImage { anchors.horizontalCenter: parent.horizontalCenter; y: 12; implicitSize: desk.icon; source: desk.picture(app.modelData) }
                            Text {
                                anchors { left: parent.left; right: parent.right; margins: 6 }
                                y: desk.icon + 18
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: desk.name(app.modelData)
                                color: Style.text
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: out
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                drag.target: app
                                drag.threshold: 10
                                property bool moved: false
                                onPressed: moved = false
                                onPositionChanged: if (drag.active) moved = true
                                onDoubleClicked: mouse => {
                                    if (mouse.button === Qt.LeftButton) { desk.launch(app.modelData); window.close() }
                                }
                                onReleased: mouse => {
                                    if (!moved) return
                                    const at = app.mapToItem(null, app.width / 2, app.height / 2), i = window.opened, id = app.modelData
                                    const inside = at.x > flyout.x && at.x < flyout.x + flyout.width && at.y > flyout.y && at.y < flyout.y + flyout.height
                                    app.x = Qt.binding(() => app.homeX)
                                    app.y = Qt.binding(() => app.homeY)
                                    if (inside) return
                                    const cell = desk.cellAt(at.x, at.y)
                                    window.close()
                                    desk.change(Desk.takeOut(desk.shown, i, id, cell.col, cell.row, desk.cols, desk.rows))
                                }
                                onClicked: mouse => {
                                    if (mouse.button !== Qt.RightButton) return
                                    const at = app.mapToItem(null, mouse.x, mouse.y), i = window.opened, id = app.modelData
                                    window.showMenu(at.x, at.y, [
                                        { text: "Вынести на рабочий стол", run: () => desk.change(Desk.takeOut(desk.shown, i, id, desk.shown[i].col, desk.shown[i].row, desk.cols, desk.rows)) },
                                        { text: "Убрать из папки", run: () => desk.change(Desk.removeFromFolder(desk.shown, i, id)) }
                                    ])
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {      // меню правой кнопки
                visible: window.menu !== null
                z: 20
                width: 240
                height: list.implicitHeight + 16
                x: window.menu ? Math.min(window.menu.x, window.width - width - 8) : 0
                y: window.menu ? Math.min(window.menu.y, window.height - height - 8) : 0
                radius: 24
                color: Style.bg
                border.width: 1
                border.color: Style.line
                MouseArea { anchors.fill: parent }
                Column {
                    id: list
                    x: 8
                    y: 8
                    Repeater {
                        model: window.menu ? window.menu.actions : []
                        Rectangle {
                            id: action
                            required property var modelData
                            width: 224
                            height: 36
                            radius: 18
                            color: press.containsMouse ? Style.soft : "transparent"
                            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: action.modelData.text; color: Style.text; font.pixelSize: 13 }
                            MouseArea {
                                id: press
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    const run = action.modelData.run
                                    window.menu = null
                                    run()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
