import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"

// Переход между столами: экран темнеет, показаны все столы и пилюли снизу.
// Окно не принимает ни мышь, ни клавиатуру.
Scope {
    id: root
    property var shell
    property var screenInfo

    readonly property var space: shell.workspaces[screenInfo.name]
    readonly property int current: space ? space.current : -1
    property int previous: -1
    property bool shown: false
    readonly property int speed: shell.settings.animations.enabled ? 200 : 0
    // Wayfire сообщает, когда переход начался и кончился; жест держит его, пока пальцы на тачпаде
    readonly property bool switching: space !== undefined && space.switching === true
    readonly property bool enabled: shell.settings.desktop.switcher
    // номера столов в переключателе: занятые окнами и тот, где ты сейчас
    readonly property var spaces: {
        const all = []
        for (let i = 0; i < (space ? space.count : 0); i++)
            if (!shell.settings.desktop.hide_empty || i === current || space.windows.some(view => view.space === i))
                all.push(i)
        return all
    }

    function appear() {
        if (!enabled) return
        shown = true
        minimum.restart()
    }

    onSwitchingChanged: {
        if (switching) appear()
        else if (!minimum.running) shown = false
    }
    onCurrentChanged: {
        if (current < 0) return
        if (previous >= 0 && previous !== current) appear()
        previous = current
    }

    // переключение клавишами мгновенное, поэтому индикатор держится не меньше этого времени
    Timer { id: minimum; interval: root.shell.settings.desktop.switch_ms; onTriggered: if (!root.switching) root.shown = false }

    Loader {
        id: loader
        property bool keep: false
        active: root.shown || keep
        sourceComponent: PanelWindow {
            screen: root.screenInfo
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            mask: Region {}

            Item {
                id: scene
                anchors.fill: parent
                opacity: 0
                states: State { name: "on"; when: root.shown; PropertyChanges { target: scene; opacity: 1 } }
                transitions: Transition { NumberAnimation { property: "opacity"; duration: root.speed; easing.type: Easing.InOutSine } }
                onOpacityChanged: loader.keep = opacity > 0

                Rectangle { anchors.fill: parent; color: "#59000000" }

                Column {
                    anchors.centerIn: parent
                    spacing: 22

                    Row {
                        id: cards
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10
                        readonly property int count: root.spaces.length
                        readonly property real cardWidth: Math.min(150, (scene.width - 80) / Math.max(1, count) - spacing)
                        Repeater {
                            model: root.spaces
                            Rectangle {
                                id: card
                                required property int modelData
                                readonly property int index: modelData
                                readonly property bool here: index === root.current
                                width: cards.cardWidth
                                height: width * scene.height / Math.max(1, scene.width)
                                radius: 8
                                color: Style.bg
                                border.width: here ? 2 : 1
                                border.color: here ? Style.accent : Style.line
                                scale: here ? 1.12 : 1
                                Behavior on scale { NumberAnimation { duration: root.speed; easing.type: Easing.OutCubic } }

                                Repeater {
                                    model: (root.space.windows || []).filter(view => view.space === card.index)
                                    Rectangle {
                                        required property var modelData
                                        x: Math.max(0, modelData.x) * card.width
                                        y: Math.max(0, modelData.y) * card.height
                                        width: Math.min(modelData.w * card.width, card.width - x)
                                        height: Math.min(modelData.h * card.height, card.height - y)
                                        radius: 3
                                        color: Style.hover
                                        border.width: 1
                                        border.color: Style.muted
                                        IconImage {
                                            anchors.centerIn: parent
                                            implicitSize: Math.min(20, parent.height - 4)
                                            readonly property var entry: DesktopEntries.heuristicLookup(parent.modelData.app)
                                            source: Quickshell.iconPath(entry ? entry.icon : parent.modelData.app, "application-x-executable")
                                        }
                                    }
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 4
                                    text: card.index + 1
                                    color: card.here ? Style.accent : Style.muted
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        Repeater {
                            model: root.spaces
                            Rectangle {
                                required property int modelData
                                readonly property int index: modelData
                                width: index === root.current ? 30 : 8
                                height: 8
                                radius: 4
                                color: index === root.current ? Style.accent : Style.muted
                                Behavior on width { NumberAnimation { duration: root.speed * 1.5; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: root.speed } }
                            }
                        }
                    }
                }
            }
        }
    }
}
