import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "ui"
import "ui/Style.js" as Style

// Длинная плитка: что играет и столбики cava. cava запускается, только пока открыт
// «Пуск» и плеер играет, поэтому в простое звуковое устройство никто не держит.
Rectangle {
    id: root
    property var shell
    readonly property var player: {
        const list = Mpris.players.values
        return list.find(item => item.isPlaying) || list[0] || null
    }
    readonly property bool playing: player !== null && player.isPlaying
    property var bars: []

    implicitHeight: 112
    radius: 14
    color: Style.card
    clip: true

    onPlayingChanged: if (!playing) bars = []

    Process {
        running: root.playing
        command: ["cava", "-p", root.shell.root + "/shell/cava.conf"]
        stdout: SplitParser { onRead: line => root.bars = line.split(";").filter(part => part !== "").map(Number) }
    }

    Row {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 3
        Repeater {
            model: 40
            Rectangle {
                required property int index
                anchors.bottom: parent.bottom
                width: 5
                radius: 2
                height: 3 + (root.bars[index] || 0) * 0.55
                color: Style.accent
                opacity: 0.55
            }
        }
    }

    Text {
        x: 14
        y: 12
        width: parent.width - 130
        elide: Text.ElideRight
        text: root.player ? (root.player.trackTitle || root.player.identity) : "Ничего не играет"
        color: Style.text
        font.pixelSize: 14
    }
    Text {
        x: 14
        y: 32
        width: parent.width - 130
        elide: Text.ElideRight
        text: root.player ? root.player.trackArtist : ""
        color: Style.muted
        font.pixelSize: 12
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 8
        visible: root.player !== null
        ArButton { text: "⏮"; leftPadding: 8; rightPadding: 8; onClicked: root.player.previous() }
        ArButton { text: root.playing ? "⏸" : "▶"; leftPadding: 8; rightPadding: 8; onClicked: root.player.togglePlaying() }
        ArButton { text: "⏭"; leftPadding: 8; rightPadding: 8; onClicked: root.player.next() }
    }
}
