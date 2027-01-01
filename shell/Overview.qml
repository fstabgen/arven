import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"

// Обзор, пока держат Super+`: занятые столы и текущий.
// Отпустили над карточкой — переезжаем на этот стол, мимо карточек — остаёмся.
Scope {
    id: root
    property var shell
    property bool open: false
    property var target: null     // карточка под мышью: [экран, стол]
    property var pending: null    // куда перейти, когда обзор погаснет
    property real released: 0
    readonly property int speed: shell.settings && shell.settings.animations.enabled ? 180 : 0

    // команды нажатия и отпускания запускаются порознь: при коротком тычке они могут обогнать друг друга
    function show() {
        if (open || Date.now() - released < 300) return
        target = null
        open = true
    }
    function commit() {
        released = Date.now()
        if (!open) return
        open = false
        if (!target) return
        pending = target
        leave.restart()
    }
    // сначала гаснет обзор, потом едут столы: переезд Wayfire рисуется поверх всего
    Timer {
        id: leave
        interval: root.speed
        onTriggered: Quickshell.execDetached([root.shell.root + "/bin/arven-workspaces", "go"].concat(root.pending))
    }

    Variants {
        model: Quickshell.screens

        Loader {
            id: loader
            required property var modelData
            property bool keep: false
            active: root.open || keep

            sourceComponent: PanelWindow {
                id: window
                screen: loader.modelData
                anchors { left: true; right: true; top: true; bottom: true }
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "arven-overview"
                WlrLayershell.layer: WlrLayer.Overlay
                readonly property var space: root.shell.workspaces[loader.modelData.name]
                readonly property var spaces: {
                    const found = []
                    for (let i = 0; i < (space ? space.count : 0); i++)
                        if (i === space.current || space.windows.some(view => view.space === i)) found.push(i)
                    return found
                }
                // стол сменили клавишами Super+N, пока обзор открыт
                readonly property int current: space ? space.current : -1
                property int opened: -1
                Component.onCompleted: opened = current
                onCurrentChanged: if (opened >= 0 && current !== opened) root.open = false

                Item {
                    id: scene
                    anchors.fill: parent
                    opacity: 0
                    states: State { name: "on"; when: root.open; PropertyChanges { target: scene; opacity: 1 } }
                    transitions: Transition { NumberAnimation { property: "opacity"; duration: root.speed; easing.type: Easing.OutCubic } }
                    onOpacityChanged: loader.keep = opacity > 0

                    Rectangle { anchors.fill: parent; color: "#b3101216" }
                    // запасной выход, если отпускание клавиши потерялось
                    MouseArea { anchors.fill: parent; onClicked: root.open = false }

                    Grid {
                        id: grid
                        anchors.centerIn: parent
                        columns: Math.max(1, Math.ceil(Math.sqrt(window.spaces.length)))
                        spacing: 20
                        scale: root.open ? 1 : 0.96
                        Behavior on scale { NumberAnimation { duration: root.speed; easing.type: Easing.OutCubic } }

                        readonly property int rows: Math.max(1, Math.ceil(window.spaces.length / columns))
                        readonly property real ratio: scene.height / Math.max(1, scene.width)
                        readonly property real cardWidth: Math.min(scene.width * 0.55,
                            (scene.width * 0.86 - spacing * (columns - 1)) / columns,
                            (scene.height * 0.8 - spacing * (rows - 1)) / rows / Math.max(0.1, ratio))

                        Repeater {
                            model: window.spaces
                            Rectangle {
                                id: card
                                required property int modelData
                                readonly property bool here: modelData === window.current
                                readonly property bool picked: hover.containsMouse
                                width: grid.cardWidth
                                height: width * grid.ratio
                                radius: 20
                                color: Style.bg
                                border.width: picked ? 3 : 1
                                border.color: picked ? Style.accent : Style.line

                                // отступ, чтобы окна не закрывали рамку
                                Item {
                                    id: desk
                                    anchors { fill: parent; margins: 4 }
                                    Repeater {
                                        model: window.space.windows.filter(view => view.space === card.modelData)
                                        Rectangle {
                                            required property var modelData
                                            x: Math.max(0, modelData.x) * desk.width
                                            y: Math.max(0, modelData.y) * desk.height
                                            width: Math.max(0, Math.min(modelData.w * desk.width, desk.width - x))
                                            height: Math.max(0, Math.min(modelData.h * desk.height, desk.height - y))
                                            radius: 10
                                            color: Style.card
                                            border.width: 1
                                            border.color: Style.hover
                                            IconImage {
                                                anchors.centerIn: parent
                                                implicitSize: Math.max(0, Math.min(48, parent.height - 8, parent.width - 8))
                                                readonly property var entry: DesktopEntries.heuristicLookup(parent.modelData.app)
                                                source: Quickshell.iconPath(entry ? entry.icon : parent.modelData.app, "application-x-executable")
                                            }
                                        }
                                    }
                                }
                                Rectangle {
                                    anchors { left: parent.left; top: parent.top; margins: 10 }
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: card.here ? Style.accent : Style.soft
                                    Text {
                                        anchors.centerIn: parent
                                        text: card.modelData + 1
                                        color: card.here ? Style.onAccent : Style.text
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                    }
                                }
                                MouseArea {
                                    id: hover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onContainsMouseChanged: {
                                        if (!root.open) return
                                        if (containsMouse) root.target = [String(window.space.id), String(card.modelData)]
                                        else if (root.target && root.target[1] === String(card.modelData)) root.target = null
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
