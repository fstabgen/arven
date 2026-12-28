import QtQuick
import "Style.js" as Style

// Перетаскиваемые «таблетки». lists: по списку на зону, остальное из names лежит в «Доступных».
Item {
    id: root
    property var titles: []
    property var names: ({})
    property var lists: []
    property var places: ({})
    property var boxes: []
    signal edited(var lists)
    implicitHeight: boxes.length ? boxes[boxes.length - 1].y + boxes[boxes.length - 1].h : 0
    onWidthChanged: layout()
    Component.onCompleted: layout()

    function zones() {
        const used = [].concat(...lists)
        return lists.concat([Object.keys(names).filter(id => used.indexOf(id) < 0)])
    }
    function chipWidth(id) { return metrics.advanceWidth(names[id] || id) + 28 }
    function layout() {
        const nextPlaces = {}, nextBoxes = []
        let top = 0
        zones().forEach((ids, zone) => {
            const boxY = top + 22
            let x = 8, y = boxY + 8
            for (const id of ids) {
                const w = chipWidth(id)
                if (x + w > width - 8 && x > 8) { x = 8; y += 40 }
                nextPlaces[id] = { x: x, y: y }
                x += w + 8
            }
            nextBoxes.push({ y: boxY, h: y + 40 - boxY, labelY: top })
            top = y + 52
        })
        places = nextPlaces
        boxes = nextBoxes
    }
    function move(id, zone, at) {
        const next = lists.map(list => list.filter(other => other !== id))
        if (zone < next.length)
            next[zone].splice(at, 0, id)
        lists = next
        layout()
        edited(next)
    }
    function drop(id, px, py) {
        let zone = boxes.findIndex(box => py >= box.y - 20 && py <= box.y + box.h + 8)
        if (zone < 0) { layout(); return }
        const others = zones()[zone].filter(other => other !== id)
        const at = others.filter(other => places[other].y + 32 < py
            || (places[other].y <= py && places[other].x + chipWidth(other) / 2 < px)).length
        move(id, zone, at)
    }

    FontMetrics { id: metrics; font.pixelSize: 13 }
    Repeater {
        model: root.boxes.length
        Item {
            required property int index
            Text { y: root.boxes[index].labelY; text: root.titles[index] || "Доступные: перетащите или нажмите"; color: Style.muted; font.pixelSize: 12 }
            Rectangle {
                y: root.boxes[index].y
                width: root.width
                height: root.boxes[index].h
                radius: Style.radius
                color: Style.card
                border.color: Style.line
                Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }
    }
    Repeater {
        model: Object.keys(root.names)
        Rectangle {
            id: chip
            required property string modelData
            readonly property var place: root.places[modelData] || ({ x: 0, y: 0 })
            x: place.x
            y: place.y
            z: area.drag.active ? 2 : 1
            width: root.chipWidth(modelData)
            height: 32
            radius: 8
            color: area.containsMouse ? Style.hover : Style.soft
            scale: area.drag.active ? 1.08 : 1
            Behavior on x { enabled: !area.pressed; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !area.pressed; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 100 } }
            Text { anchors.centerIn: parent; text: root.names[chip.modelData]; color: Style.text; font.pixelSize: 13 }
            MouseArea {
                id: area
                property bool dragged: false
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                drag.target: chip
                drag.onActiveChanged: if (drag.active) dragged = true
                onPressed: dragged = false
                onReleased: {
                    const px = chip.x + chip.width / 2, py = chip.y + chip.height / 2
                    const wasDragged = dragged
                    // перетаскивание разорвало привязку, восстанавливаем
                    chip.x = Qt.binding(() => chip.place.x)
                    chip.y = Qt.binding(() => chip.place.y)
                    if (wasDragged) {
                        root.drop(chip.modelData, px, py)
                    } else {
                        const inPool = [].concat(...root.lists).indexOf(chip.modelData) < 0
                        const zone = inPool ? 0 : root.lists.length
                        root.move(chip.modelData, zone, inPool ? root.lists[0].length : 0)
                    }
                }
            }
        }
    }
}
