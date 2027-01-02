import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"
import "js/Dock.js" as Dock

// Док (panel.mode = "dock"). Виден, пока окна его не задевают; если окно заезжает на его место,
// прячется и выезжает поверх, когда курсор подводят к нижнему краю.
// Место на экране он не занимает.
PanelWindow {
    id: dock
    property var shell
    readonly property var space: shell.workspaces[screen.name]
    // какое-то окно этого стола заезжает на место дока
    readonly property bool covered: {
        if (space === undefined) return false
        const left = (screen.width - box.width) / 2 / screen.width
        return Dock.covered(space.windows, space.current,
                            { left: left, right: 1 - left, top: 1 - (size + 6) / screen.height })
    }
    readonly property bool shown: !covered || shell.launcherOpen || hover.hovered || linger.running
    readonly property int size: shell.dockHeight
    readonly property var items: Dock.items(shell.settings.panel.pinned, Array.from(ToplevelManager.toplevels.values),
                                            name => DesktopEntries.heuristicLookup(name))
    property string dragKey: ""
    property var dropAt: null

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
            const next = Dock.reorder(shell.settings.panel.pinned, key, dropAt.key, dropAt.after)
            shell.save(s => { s.panel.pinned = next })
        }
        dropAt = null
        dragKey = ""
    }
    function cancelDrag() {
        dropAt = null
        dragKey = ""
    }

    anchors { left: true; right: true; bottom: true }
    implicitHeight: size + 8
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    // мышь ловится только под самим доком; у спрятанного — тонкой полоской у края
    mask: Region { item: zone }

    function show(window) {
        window.minimized = false
        window.activate()
    }

    // щелчок: запустить, показать, свернуть или перейти к следующему окну программы
    function press(item) {
        const list = item.windows
        if (!list.length) return item.entry.execute()
        const at = list.findIndex(window => window.activated)
        if (at < 0) show(list[0])
        else if (list.length > 1) show(list[(at + 1) % list.length])
        else list[0].minimized = true
    }

    Item {
        anchors.fill: parent
        HoverHandler {
            id: hover
            onHoveredChanged: if (!hovered) linger.restart()
        }
    }
    Timer { id: linger; interval: 350 }

    Item {
        id: zone
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: box.width
        height: dock.shown ? parent.height : 2
    }

    Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        width: row.implicitWidth + 16
        height: dock.size
        y: dock.shown ? dock.height - height - 6 : dock.height
        visible: y < dock.height
        radius: 18
        color: Qt.alpha(Style.bg, (dock.shell.settings.panel.opacity ?? 100) / 100)
        border.width: 1
        border.color: Style.line
        Behavior on y { NumberAnimation { duration: dock.shell.settings.animations.enabled ? 180 : 0; easing.type: Easing.OutCubic } }

        Garland {
            z: 1
            x: 12
            width: parent.width - 24
            visible: Season.garland
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: dock.items
                Rectangle {
                    id: app
                    required property var modelData
                    readonly property bool active: modelData.windows.some(window => window.activated)
                    readonly property bool isPinnedItem: modelData.pinned === true
                    readonly property string pinId: modelData.pinId || modelData.key || ""
                    readonly property var tipInfo: Dock.tooltip(modelData)
                    property bool dragMoved: false
                    property real pressX: 0
                    width: dock.size - 12
                    height: width
                    radius: 12
                    color: area.containsMouse ? Style.hover : active ? Style.card : "transparent"
                    opacity: dock.dragKey === pinId ? 0.55 : 1
                    IconImage {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        implicitSize: parent.width - 14
                        source: Quickshell.iconPath(app.modelData.icon, "application-x-executable")
                    }
                    // точка под запущенной программой
                    Rectangle {
                        visible: app.modelData.windows.length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: app.active ? 14 : 4
                        height: 4
                        radius: 2
                        color: app.active ? Style.accent : Style.muted
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onPressed: mouse => {
                            if (mouse.button === Qt.LeftButton) { app.dragMoved = false; app.pressX = mouse.x }
                        }
                        onPositionChanged: mouse => {
                            if (!area.pressed || !app.isPinnedItem || mouse.buttons !== Qt.LeftButton) return
                            if (!app.dragMoved && Math.abs(mouse.x - app.pressX) < 8) return
                            if (!app.dragMoved) {
                                app.dragMoved = true
                                dock.dragKey = app.pinId
                                tipTimer.stop()
                                tip.open = false
                            }
                            if (dock.dragKey === app.pinId)
                                dock.updateDrop(area.mapToItem(row, mouse.x, mouse.y).x)
                        }
                        onReleased: if (app.dragMoved) dock.finishDrag(app.pinId)
                        onCanceled: if (app.dragMoved) { dock.cancelDrag(); app.dragMoved = false }
                        onContainsMouseChanged: {
                            if (containsMouse) tipTimer.restart()
                            else { tipTimer.stop(); tip.open = false }
                        }
                        onClicked: mouse => {
                            if (app.dragMoved) { app.dragMoved = false; return }
                            tipTimer.stop()
                            tip.open = false
                            if (mouse.button === Qt.RightButton) { dock.shell.toggleMenu(app); return }
                            // средней кнопкой — ещё одно окно
                            if (mouse.button === Qt.MiddleButton) { if (app.modelData.entry) app.modelData.entry.execute() }
                            else dock.press(app.modelData)
                        }
                    }
                    Timer { id: tipTimer; interval: 450; onTriggered: tip.open = true }
                    AppTip {
                        id: tip
                        owner: app
                        below: false
                        heading: app.tipInfo.heading
                        details: app.tipInfo.details
                    }
                    AppMenu {
                        shell: dock.shell
                        owner: app
                        entry: app.modelData.entry || null
                        windows: app.modelData.windows || []
                        pinKey: app.pinId
                        pinned: app.isPinnedItem
                        below: false
                        open: dock.shell.openMenu === app
                        onDismissed: dock.shell.closeMenu(app)
                    }
                }
            }

            Rectangle {
                visible: dock.items.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: dock.size - 24
                color: Style.line
            }

            Rectangle {
                width: dock.size - 12
                height: width
                radius: 12
                color: start.containsMouse ? Style.hover : "transparent"
                Image {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    height: width
                    source: "file://" + dock.shell.root + "/assets/mark.svg"
                    sourceSize: Qt.size(64, 64)
                    fillMode: Image.PreserveAspectFit
                }
                MouseArea {
                    id: start
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: dock.shell.openLauncher()
                }
            }
        }
        // куда встанет перетаскиваемый значок
        Rectangle {
            visible: dock.dragKey !== "" && dock.dropAt !== null
            x: row.x + (dock.dropAt ? (dock.dropAt.after ? dock.dropAt.x + dock.dropAt.width + 1 : dock.dropAt.x - 2) : 0)
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: dock.size - 18
            radius: 2
            color: Style.accent
            z: 20
        }
    }
}
