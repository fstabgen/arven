import QtQuick
import QtQuick.Controls

// Прокрутка страницы: ползунок стоит в поле gutter правее содержимого.
ScrollView {
    id: view
    readonly property int gutter: 12
    rightPadding: gutter
    contentWidth: availableWidth
    clip: true
    ScrollBar.vertical: ArScrollBar {
        parent: view
        x: view.width - width
        y: view.topPadding
        height: view.availableHeight
    }
}
