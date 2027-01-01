import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "ui"

// Экран замораживается, выделяется область, под ней кнопки.
Scope {
    id: service
    property var shell
    property bool active: false
    readonly property string temp: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/arven-shot"

    function open() {
        if (active || grab.running) return
        grab.command = [shell.root + "/bin/arven-shot", "grab"].concat(Quickshell.screens.map(screen => screen.name))
        grab.running = true
    }

    Process {
        id: grab
        onExited: exitCode => {
            if (exitCode !== 0) return
            // меню панели держит захват мыши, и выделение не выходит за его края.
            // на снимке оно уже есть, поэтому закрываем
            service.shell.openMenu = null
            Qt.callLater(() => service.active = true)
        }
    }

    Variants {
        model: service.active ? Quickshell.screens : []

        PanelWindow {
            id: overlay
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property point start
            property rect area: Qt.rect(0, 0, 0, 0)
            readonly property bool selected: area.width > 4 && area.height > 4
            readonly property string file: service.temp + "/" + modelData.name + ".png"

            function finish(action) {
                if (!selected || picture.status !== Image.Ready) return
                // координаты окна переводим в пиксели картинки
                const sx = picture.implicitWidth / picture.width
                const sy = picture.implicitHeight / picture.height
                const geometry = Math.round(area.width * sx) + "x" + Math.round(area.height * sy)
                               + "+" + Math.round(area.x * sx) + "+" + Math.round(area.y * sy)
                Quickshell.execDetached([service.shell.root + "/bin/arven-shot", "crop", file, geometry, action])
                service.active = false
            }
            function whole() { area = Qt.rect(0, 0, width, height) }

            component Shade: Rectangle { color: "#99101216" }

            Image {
                id: picture
                anchors.fill: parent
                cache: false
                source: "file://" + overlay.file
            }

            // затемнение вокруг выделения
            Shade { width: picture.width; height: overlay.area.y }
            Shade { y: overlay.area.y + overlay.area.height; width: picture.width; height: picture.height - y }
            Shade { y: overlay.area.y; width: overlay.area.x; height: overlay.area.height }
            Shade { x: overlay.area.x + overlay.area.width; y: overlay.area.y; width: picture.width - x; height: overlay.area.height }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.CrossCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) { service.active = false; return }
                    overlay.start = Qt.point(mouse.x, mouse.y)
                    overlay.area = Qt.rect(mouse.x, mouse.y, 0, 0)
                }
                onPositionChanged: mouse => {
                    if (!(mouse.buttons & Qt.LeftButton)) return
                    const x = Math.max(0, Math.min(width, mouse.x))
                    const y = Math.max(0, Math.min(height, mouse.y))
                    overlay.area = Qt.rect(Math.min(x, overlay.start.x), Math.min(y, overlay.start.y),
                                           Math.abs(x - overlay.start.x), Math.abs(y - overlay.start.y))
                }
            }

            Rectangle {
                visible: overlay.selected
                x: overlay.area.x
                y: overlay.area.y
                width: overlay.area.width
                height: overlay.area.height
                color: "transparent"
                border.width: 2
                border.color: Style.accent
                Rectangle {
                    y: parent.y > 30 ? -28 : 6
                    x: 6
                    width: size.implicitWidth + 16
                    height: 22
                    radius: 8
                    color: Style.bg
                    Text { id: size; anchors.centerIn: parent; color: Style.text; font.pixelSize: 12
                           text: Math.round(overlay.area.width) + " × " + Math.round(overlay.area.height) }
                }
            }

            Text {
                visible: !overlay.selected
                anchors.centerIn: parent
                text: "Выделите область"
                color: Style.text
                font.pixelSize: 24
                font.weight: Font.DemiBold
            }

            Rectangle {
                visible: overlay.selected
                width: buttons.width + 12
                height: 48
                radius: Style.radius
                color: Style.bg
                border.width: 1
                border.color: Style.line
                x: Math.max(8, Math.min(picture.width - width - 8, overlay.area.x + overlay.area.width / 2 - width / 2))
                // под выделением, а если не влезает, внутри у нижнего края
                y: {
                    const below = overlay.area.y + overlay.area.height + 10
                    return below + height < picture.height ? below : picture.height - height - 10
                }
                MouseArea { anchors.fill: parent }  // щелчки по панели не начинают выделение
                Row {
                    id: buttons
                    anchors.centerIn: parent
                    spacing: 4
                    ArIconButton {
                        source: "file://" + service.shell.root + "/assets/icons/edit.svg"
                        hint: "Изменить"
                        onClicked: overlay.finish("edit")
                    }
                    ArButton { text: "Сохранить"; primary: true; onClicked: overlay.finish("save") }
                    ArIconButton {
                        source: "file://" + service.shell.root + "/assets/icons/fullscreen.svg"
                        hint: "Во весь экран"
                        onClicked: overlay.whole()
                    }
                    ArIconButton {
                        source: "file://" + service.shell.root + "/assets/icons/cancel.svg"
                        hint: "Отмена"
                        onClicked: service.active = false
                    }
                }
            }

            Item {
                focus: true
                Keys.onEscapePressed: service.active = false
                Keys.onReturnPressed: overlay.finish("save")
                Keys.onEnterPressed: overlay.finish("save")
            }
        }
    }
}
