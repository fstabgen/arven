import QtQuick

// Метель: снег несётся наискось, гуще всего на переднем крае.
Item {
    id: blizzard
    property real front: 0      // где сейчас край метели
    property real time: 0       // растёт примерно на 10 в секунду
    clip: true

    Repeater {
        model: 260
        Rectangle {
            required property int index
            readonly property real a: (index * 0.618034) % 1
            readonly property real b: (index * 0.754877) % 1
            readonly property bool near: index % 3 !== 0      // две трети толпятся у края
            readonly property real speed: 60 + b * 80
            x: ((a * (blizzard.width + 300) + blizzard.time * speed) % (blizzard.width + 300)) - 150
            y: (near ? blizzard.front + (b - 0.6) * 280 : Math.min(blizzard.front, blizzard.height) * ((b * 7) % 1))
               + 12 * Math.sin(blizzard.time + index)
            width: 6 + b * 26
            height: 2 + a * 4
            radius: height / 2
            rotation: 14
            color: "#F4F7FD"
            opacity: 0.35 + a * 0.6
        }
    }
}
