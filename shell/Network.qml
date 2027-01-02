import QtQuick
import Quickshell
import Quickshell.Io
import "js/Net.js" as Net

// Состояние сети через NetworkManager: одно на все экраны.
// Пароль передаётся на вход nmcli, а не в командной строке.
Scope {
    id: net
    property bool powered: true
    property var wifi: null       // { device, state, connection }
    property var wired: null
    property var list: []
    property var saved: []
    property var info: ({})       // адрес, шлюз, DNS активного подключения
    property string status: ""
    property string failed: ""    // сеть, которой нужен пароль заново
    property string secret: ""
    property string target: ""

    readonly property var current: list.find(item => item.active) || null
    readonly property bool online: (wired !== null && wired.state.startsWith("connected"))
                                || (wifi !== null && wifi.state.startsWith("connected"))

    function refresh() { debounce.restart() }

    function run(argv, message, ssid, password) {
        if (action.running) return
        status = message
        target = ssid || ""
        secret = password || ""
        failed = ""
        action.command = argv
        action.running = true
    }

    function connect(ssid, password) {
        if (password) run(["nmcli", "--ask", "device", "wifi", "connect", ssid], "Подключаюсь к " + ssid + "…", ssid, password)
        else if (saved.includes(ssid)) run(["nmcli", "connection", "up", "id", ssid], "Подключаюсь к " + ssid + "…", ssid)
        else run(["nmcli", "device", "wifi", "connect", ssid], "Подключаюсь к " + ssid + "…", ssid)
    }
    function disconnect() { if (wifi) run(["nmcli", "device", "disconnect", wifi.device], "Отключаюсь…") }
    function connectWired() { if (wired) run(["nmcli", "device", "connect", wired.device], "Подключаю кабель…") }
    function disconnectWired() { if (wired) run(["nmcli", "device", "disconnect", wired.device], "Отключаю кабель…") }
    function forget(ssid) { run(["nmcli", "connection", "delete", "id", ssid], "Забываю " + ssid + "…") }
    function toggle(on) { run(["nmcli", "radio", "wifi", on ? "on" : "off"], "") }
    function rescan() {
        status = "Ищу сети…"
        scanner.rescan = true
        scanner.running = true
    }

    Process {
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: data => net.refresh() }
    }
    Timer {
        id: debounce
        interval: 400
        onTriggered: { radio.running = true; devices.running = true; profiles.running = true; scanner.running = true }
    }
    // уровень сигнала монитор не сообщает
    Timer { interval: 30000; running: true; repeat: true; onTriggered: net.refresh() }
    Component.onCompleted: refresh()

    Process {
        id: radio
        command: ["nmcli", "radio", "wifi"]
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector { onStreamFinished: net.powered = text.trim() === "enabled" }
    }
    Process {
        id: devices
        command: ["nmcli", "-t", "-f", "TYPE,STATE,DEVICE,CONNECTION", "device"]
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector {
            onStreamFinished: {
                const found = Net.links(text)
                net.wifi = found.wifi
                net.wired = found.wired
                const active = found.wired && found.wired.state.startsWith("connected") ? found.wired : found.wifi
                if (active && active.state.startsWith("connected")) {
                    details.command = ["nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS", "device", "show", active.device]
                    details.running = true
                } else net.info = ({})
            }
        }
    }
    Process {
        id: details
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector { onStreamFinished: net.info = Net.details(text) }
    }
    Process {
        id: profiles
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector { onStreamFinished: net.saved = Net.saved(text) }
    }
    Process {
        id: scanner
        property bool rescan: false
        command: ["nmcli", "-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID,RATE,FREQ", "device", "wifi", "list",
                  "--rescan", rescan ? "yes" : "no"]
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector { onStreamFinished: net.list = Net.networks(text) }
        onExited: {
            if (rescan && net.status === "Ищу сети…") net.status = ""
            rescan = false
        }
    }
    Process {
        id: action
        stdinEnabled: true
        environment: ({ LC_ALL: "C.UTF-8" })
        onStarted: if (net.secret !== "") { write(net.secret + "\n"); net.secret = "" }
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            net.status = exitCode === 0 ? "" : "Не получилось: " + errors.text.trim()
            if (exitCode !== 0) net.failed = net.target
            net.refresh()
        }
    }
}
