import QtQuick
import QtQuick.Effects
import "ui"

// Фон блокировки: обои, размытые и приглушённые цветом темы.
Item {
    id: backdrop
    property string picture: ""
    property real blur: 0.7      // 0..1
    property real dim: 0.4       // 0..0.9

    Rectangle { anchors.fill: parent; color: Style.bg }
    Item {
        id: holder
        anchors.fill: parent
        clip: true
        Image {
            id: photo
            anchors.fill: parent
            source: backdrop.picture
            fillMode: Image.PreserveAspectCrop
        }
    }
    // если эффект не сработает, под ним останутся обычные обои
    MultiEffect {
        anchors.fill: parent
        source: holder
        visible: photo.status === Image.Ready && backdrop.blur > 0
        blurEnabled: true
        blur: backdrop.blur
        blurMax: 64
        autoPaddingEnabled: false
    }
    Rectangle { anchors.fill: parent; color: Style.bg; opacity: backdrop.dim }
}
