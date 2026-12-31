import QtQuick
import QtQuick.Shapes
import QtQuick.Controls
import "ui"

// Маленький выпадающий список.
Rectangle {
    id: drop
    property var options: []
    property string value: ""
    property bool open: false
    signal picked(string name)

    implicitWidth: 116
    implicitHeight: 34
    radius: 17
    color: open || head.containsMouse ? Style.hover : Style.card
    border.width: 1
    border.color: open ? Style.accent : Style.line
    opacity: enabled ? 1 : 0.5

    Text {
        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
        text: drop.value
        color: Style.text
        font.pixelSize: 14
    }
    Shape {
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 16
        height: 10
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Style.accent
            strokeWidth: 2.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M2 2l6 6 6-6" }
        }
        rotation: drop.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: 160 } }
    }
    MouseArea {
        id: head
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: drop.open = !drop.open
    }

    Popup {
        y: drop.height + 6
        width: drop.width
        padding: 5
        visible: drop.open
        onClosed: drop.open = false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 130 }
            NumberAnimation { property: "scale"; from: 0.92; to: 1; duration: 130; easing.type: Easing.OutCubic }
        }
        background: Rectangle { color: Style.card; radius: 14; border.width: 1; border.color: Style.line }
        contentItem: Column {
            Repeater {
                model: drop.options
                Rectangle {
                    id: option
                    required property string modelData
                    width: parent.width
                    height: 30
                    radius: 10
                    color: over.containsMouse ? Style.hover : "transparent"
                    Text {
                        anchors { left: parent.left; leftMargin: 11; verticalCenter: parent.verticalCenter }
                        text: option.modelData
                        color: option.modelData === drop.value ? Style.accent : Style.text
                        font.pixelSize: 14
                        font.weight: option.modelData === drop.value ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        id: over
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            drop.open = false
                            drop.picked(option.modelData)
                        }
                    }
                }
            }
        }
    }
}
