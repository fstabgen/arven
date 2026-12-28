import QtQuick
import QtQuick.Layouts
import "ui"
import "ui/Style.js" as Style

// ТОЛЬКО ДЛЯ main: ручное управление анимациями. перед выпуском в stable файл удаляется.
Rectangle {
    id: debug
    property var page
    implicitHeight: buttons.implicitHeight + 12
    radius: Style.radius
    color: Style.side

    Flow {
        id: buttons
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
        spacing: 2
        Text { text: "тест:"; color: Style.muted; font.pixelSize: 13; height: 30; verticalAlignment: Text.AlignVCenter; rightPadding: 4 }
        Repeater {
            model: ["нет обновления", "есть обновление", "запуск", "+15%", "конец", "конец с перезагрузкой", "ошибка", "сброс"]
            ArButton {
                required property string modelData
                implicitHeight: 30
                leftPadding: 9
                rightPadding: 9
                text: modelData
                onClicked: debug.page.test(modelData)
            }
        }
    }
}
