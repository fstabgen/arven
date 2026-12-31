import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "ui"

// Быстрые переключатели: встают на место cava, когда в «Пуске» открыты уведомления.
Grid {
    id: root
    property var shell
    property var service
    property bool awake: false
    readonly property string night: shell.settings.night.mode
    columns: 2
    spacing: 8

    // «не засыпать» живёт отдельным файлом, а не в настройках
    Process {
        running: true
        command: ["sh", "-c", 'test -e "${XDG_RUNTIME_DIR:-/tmp}/arven-awake" && echo 1 || echo 0']
        stdout: StdioCollector { onStreamFinished: root.awake = text.trim() === "1" }
    }

    readonly property var items: [
        { on: root.service.quiet,
          text: "Не беспокоить",
          icon: "M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9M10.3 21a2 2 0 0 0 3.4 0" + (root.service.quiet ? "M3 3l18 18" : ""),
          run: () => root.service.quietRequested() },
        { on: root.night !== "off",
          text: "Ночной свет",
          icon: "M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z",
          run: () => { const next = root.night === "off" ? "on" : "off"; root.shell.save(s => s.night.mode = next) } },
        { on: root.awake,
          text: "Не засыпать",
          icon: "M18 8h1a4 4 0 0 1 0 8h-1M2 8h16v9a4 4 0 0 1-4 4H6a4 4 0 0 1-4-4zM6 1v3M10 1v3M14 1v3",
          run: () => { Quickshell.execDetached([root.shell.root + "/bin/arven-idle", "awake"]); root.awake = !root.awake } },
        { on: false,
          text: "Снимок",
          icon: "M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3M15 12a3 3 0 1 1-6 0a3 3 0 1 1 6 0",
          run: () => { root.service.active = false; root.service.screenshot() } }
    ]

    Repeater {
        model: 4                    // число, чтобы кнопки не пересоздавались при переключении
        Rectangle {
            id: chip
            required property int index
            readonly property var item: root.items[index]
            readonly property color ink: item.on ? Style.onAccent : Style.text
            width: (root.width - root.spacing) / 2
            height: (root.height - root.spacing) / 2
            radius: area.pressed ? 14 : height / 2
            color: item.on ? Style.accent : area.containsMouse ? Style.hover : Style.card
            Behavior on radius { NumberAnimation { duration: root.service.speed } }
            Behavior on color { ColorAnimation { duration: root.service.speed } }

            Shape {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                scale: 0.85
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: chip.ink
                    strokeWidth: 2
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: chip.item.icon }
                }
            }
            Text {
                x: 48
                width: parent.width - x - 10
                anchors.verticalCenter: parent.verticalCenter
                text: chip.item.text
                elide: Text.ElideRight
                color: chip.ink
                font.pixelSize: 13
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: chip.item.run()
            }
        }
    }
}
