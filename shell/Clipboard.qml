import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "ui"
import "ui/Style.js" as Style

// История буфера (Super+V). Enter — снова положить в буфер, Del — забыть.
Scope {
    id: store
    property var shell
    property bool active: false
    property var entries: []
    readonly property var options: shell.settings ? shell.settings.clipboard : null
    readonly property string cache: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/arven-clip"
    readonly property int speed: shell.settings && shell.settings.animations.enabled ? 160 : 0

    function toggle() { active = !active }
    onActiveChanged: if (active) list.running = true

    function parse(text) {
        return text.split("\n").filter(line => line.indexOf("\t") > 0).map(line => {
            const tab = line.indexOf("\t")
            const body = line.slice(tab + 1)
            const image = /^\[\[ binary data .* (png|jpg|jpeg|bmp|webp) (\d+x\d+) \]\]$/.exec(body)
            return { id: line.slice(0, tab), text: body, image: image ? image[2] : "" }
        })
    }

    function copy(entry) {
        if (!entry) return
        // номер идёт аргументом, само содержимое через командную строку не проходит
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\t" "$1" | cliphist decode | wl-copy', "sh", entry.id])
        active = false
    }

    function forget(entry) {
        if (!entry) return
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist delete; rm -f "$2/$1"', "sh", entry.id, cache])
        entries = entries.filter(other => other.id !== entry.id)
    }

    function wipe() {
        Quickshell.execDetached(["sh", "-c", 'cliphist wipe; rm -rf "$1"', "sh", cache])
        entries = []
    }

    Process {
        id: list
        command: ["cliphist", "list"]
        stdout: StdioCollector { onStreamFinished: store.entries = store.parse(text) }
    }

    Loader {
        active: store.active
        sourceComponent: PanelWindow {
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            MouseArea { anchors.fill: parent; onClicked: store.active = false }

            Rectangle {
                id: box
                anchors.centerIn: parent
                width: Math.min(520, parent.width - 32)
                height: Math.min(560, parent.height - 100)
                radius: 20
                color: Style.bg
                border.width: 1
                border.color: Style.line
                property real appear: 0
                opacity: appear
                scale: 0.96 + appear * 0.04
                Component.onCompleted: rise.start()
                NumberAnimation { id: rise; target: box; property: "appear"; to: 1; duration: store.speed; easing.type: Easing.OutCubic }
                MouseArea { anchors.fill: parent }

                readonly property var rows: store.entries.filter(e => e.text.toLowerCase().indexOf(input.text.toLowerCase()) >= 0)

                Text {
                    x: 20
                    y: 22
                    text: "буфер"
                    color: Style.text
                    font.pixelSize: 18
                    font.letterSpacing: 4
                }
                ArButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 16
                    text: "очистить"
                    visible: store.entries.length > 0
                    onClicked: store.wipe()
                }
                ArField {
                    id: input
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; topMargin: 62 }
                    height: 40
                    placeholderText: "Найти в истории…"
                    Component.onCompleted: forceActiveFocus()
                    onTextChanged: history.currentIndex = 0
                    onAccepted: store.copy(box.rows[history.currentIndex])
                    Keys.onEscapePressed: store.active = false
                    Keys.onUpPressed: history.decrementCurrentIndex()
                    Keys.onDownPressed: history.incrementCurrentIndex()
                    Keys.onDeletePressed: store.forget(box.rows[history.currentIndex])
                }
                Text {
                    anchors.centerIn: history
                    visible: box.rows.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    text: store.options && !store.options.enabled ? "история выключена в настройках"
                        : input.text ? "не нашлось" : "пусто. скопируйте что-нибудь"
                    color: Style.muted
                    font.pixelSize: 14
                }
                ListView {
                    id: history
                    anchors { left: parent.left; right: parent.right; top: input.bottom; bottom: hint.top; margins: 14; topMargin: 10; bottomMargin: 8 }
                    clip: true
                    spacing: 6
                    model: box.rows
                    highlightMoveDuration: 0
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool here: ListView.isCurrentItem
                        width: ListView.view.width
                        height: modelData.image ? 96 : Math.max(44, label.implicitHeight + 22)
                        radius: Style.radius
                        color: here ? Style.card : "transparent"
                        // полоска слева показывает выбранную строку
                        Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 3; height: parent.height - 20; radius: 2; color: Style.accent; visible: row.here }
                        Text {
                            id: label
                            visible: !row.modelData.image
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 14 }
                            text: row.modelData.text
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            color: Style.text
                            font.pixelSize: 13
                        }
                        Image {
                            id: picture
                            x: 14
                            y: 8
                            width: parent.width - 120
                            height: 80
                            fillMode: Image.PreserveAspectFit
                            horizontalAlignment: Image.AlignLeft
                            sourceSize.height: 160
                        }
                        Text {
                            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            text: row.modelData.image
                            color: Style.muted
                            font.pixelSize: 11
                        }
                        Process {
                            running: row.modelData.image !== ""
                            command: ["sh", "-c", 'umask 077; mkdir -p "$1"; [ -s "$1/$2" ] || printf "%s\\t" "$2" | cliphist decode >"$1/$2"',
                                      "sh", store.cache, row.modelData.id]
                            onExited: exitCode => { if (exitCode === 0) picture.source = "file://" + store.cache + "/" + row.modelData.id }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: history.currentIndex = row.index
                            onClicked: mouse => mouse.button === Qt.RightButton ? store.forget(row.modelData) : store.copy(row.modelData)
                        }
                    }
                }
                Text {
                    id: hint
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 12 }
                    text: "enter — в буфер, потом ctrl+v  ·  del — забыть"
                    color: Style.muted
                    font.pixelSize: 11
                }
            }
        }
    }
}
