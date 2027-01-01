import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Кто сейчас слушает микрофон и смотрит в камеру.
Scope {
    id: privacy
    property string root: ""
    readonly property var links: Pipewire.linkGroups.values.filter(link => link.source && link.target)
    // камеру многие программы открывают напрямую, мимо PipeWire
    property var direct: []

    readonly property var mic: unique(links
        .filter(link => link.source.audio && !link.source.isStream && !link.source.isSink   // монитор выхода не микрофон
                     && link.target.isStream && link.target.properties["stream.monitor"] !== "true")
        .map(link => name(link.target)))
    readonly property var camera: unique(links.filter(link => isCamera(link.source))
        .map(link => name(link.target)).concat(direct))
    readonly property bool busy: mic.length > 0 || camera.length > 0

    function isCamera(node) {
        if (node.type !== PwNodeType.VideoSource) return false    // демонстрация экрана не камера
        const p = node.properties
        return p["media.role"] === "Camera" || p["device.api"] === "v4l2" || p["device.api"] === "libcamera"
    }
    function name(node) { return node.properties["application.name"] || node.description || node.name }
    function unique(list) { return list.filter((item, i) => item && list.indexOf(item) === i) }

    PwObjectTracker {
        objects: privacy.links.reduce((all, link) => all.concat([link.source, link.target]), [])
    }

    Process {
        id: scan
        command: [privacy.root + "/bin/arven-camera"]
        stdout: StdioCollector { onStreamFinished: privacy.direct = text.split("\n").filter(line => line) }
    }
    Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: scan.running = true }
}
