import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Style.js" as Style

// Список раскладок, первая включена при входе.
ColumnLayout {
    id: root
    property string value: "us"
    signal edited(string next)
    readonly property var names: ({ us: "Английская", ru: "Русская", ua: "Украинская", de: "Немецкая",
        fr: "Французская", es: "Испанская", pl: "Польская", kz: "Казахская", by: "Белорусская" })
    readonly property var used: value.split(",").filter(code => code)
    readonly property var free: Object.keys(names).filter(code => used.indexOf(code) < 0)
    function set(list) { value = list.join(","); edited(value) }
    spacing: 6

    Repeater {
        model: root.used
        Rectangle {
            required property string modelData
            Layout.fillWidth: true
            implicitHeight: 40
            radius: Style.radius
            color: Style.card
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; color: Style.text; font.pixelSize: 14
                   text: (root.names[parent.modelData] || parent.modelData) + "  " + parent.modelData }
            ArButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "×"
                enabled: root.used.length > 1
                onClicked: root.set(root.used.filter(code => code !== parent.modelData))
            }
        }
    }
    ArSelect {
        Layout.fillWidth: true
        model: ["+ Добавить раскладку"].concat(root.free.map(code => root.names[code]))
        currentIndex: 0
        onActivated: index => {
            if (index > 0)
                root.set(root.used.concat([root.free[index - 1]]))
            currentIndex = 0
        }
    }
}
