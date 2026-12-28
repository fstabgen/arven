import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"
import "ui/Style.js" as Style

// Обновления Arven и снимки системы. Всё с правами root идёт через sudo:
// пароль передаётся только на вход программы.
ColumnLayout {
    id: page
    spacing: 12

    property string root
    // «Arven Store» в «Пуске» открывает окно сразу на магазине
    property int tab: Quickshell.env("ARVEN_TAB") === "store" ? 2 : 0
    property string status: ""
    property bool busy: check.running || action.running

    property string current: ""
    property string next: ""
    property string level: ""
    property var changes: []
    property string channel: ""

    property bool rollbackOn: false
    property var snapshots: []

    // что сделать после ввода пароля
    property var pending: null
    property string pendingText: ""
    property string secret: ""
    property bool rebootNeeded: false

    function refresh() {
        check.running = true
        mounted.running = true
    }

    function parse(text) {
        const found = { channel: "", current: "", next: "", level: "", changes: [] }
        for (const line of text.split("\n")) {
            const at = line.indexOf("=")
            const key = line.slice(0, at), value = line.slice(at + 1)
            if (key === "channel") found.channel = value
            else if (key === "current") found.current = value
            else if (key === "new") found.next = value
            else if (key === "level") found.level = value
            else if (key === "change") found.changes.push(value)
        }
        channel = found.channel
        current = found.current
        next = found.next
        level = found.level
        changes = found.changes
    }

    function ask(text, done) {
        pendingText = text
        pending = done
    }

    function run(argv, password, done) {
        secret = password
        action.done = done
        action.command = argv
        action.running = true
    }

    function update(password) {
        status = "Обновляю…"
        run([root + "/bin/arven-update", "--gui"], password, code => {
            if (code === 3) {
                status = ""
                ask("Нужно доставить пакеты. Введите пароль:", update)
                return
            }
            status = code === 0 ? "Обновлено. Перезагрузите компьютер, чтобы всё применилось." : "Не получилось: " + errors.text.trim()
            if (code === 0) rebootNeeded = true
            refresh()
        })
    }

    function setChannel(name) {
        if (name === channel || busy) return
        status = ""
        switcher.command = [root + "/bin/arven-update", "--channel", name]
        switcher.running = true
    }

    // только копия из /usr/local/bin: её не может подменить обычный пользователь
    function snapshot(args, password, message) {
        run(["sudo", "-S", "-k", "-p", "", "/usr/local/bin/arven-snapshot"].concat(args), password, code => {
            status = code === 0 ? message : "Не получилось: " + errors.text.trim()
            if (code === 0 && args[0] === "rollback") rebootNeeded = true
            refresh()
        })
    }

    Process {
        id: check
        command: [page.root + "/bin/arven-update", "--status"]
        stdout: StdioCollector { onStreamFinished: page.parse(text) }
        onExited: exitCode => { if (exitCode !== 0) page.status = "Не удалось проверить обновления. Есть сеть?" }
    }
    Process {
        id: mounted
        command: ["mountpoint", "-q", "/.snapshots"]
        onExited: exitCode => {
            page.rollbackOn = exitCode === 0
            if (page.rollbackOn) list.running = true
        }
    }
    Process {
        id: list
        command: ["ls", "-1r", "/.snapshots"]
        stdout: StdioCollector { onStreamFinished: page.snapshots = text.split("\n").filter(name => name) }
    }
    Process {
        id: action
        property var done: null
        stdinEnabled: true
        onStarted: {
            write(page.secret + "\n")
            page.secret = ""
        }
        stderr: StdioCollector { id: errors }
        onExited: exitCode => done(exitCode)
    }
    Process { id: reboot; command: ["systemctl", "reboot"] }
    Process { id: switcher; onExited: page.refresh() }

    Component.onCompleted: refresh()

    RowLayout {
        ArButton { text: "Обновления"; active: page.tab === 0; onClicked: page.tab = 0 }
        ArButton { text: "Снимки"; active: page.tab === 1; onClicked: page.tab = 1 }
        ArButton { text: "Магазин"; active: page.tab === 2; onClicked: page.tab = 2 }
        Item { Layout.fillWidth: true }
    }

    Store {
        visible: page.tab === 2
        root: page.root
        Layout.fillWidth: true
        Layout.fillHeight: true
    }

    // ---------- обновления ----------
    ColumnLayout {
        visible: page.tab === 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 10
        Text {
            text: check.running ? "Ищу обновления…"
                : page.level ? "Доступно " + page.level + " обновление"
                : page.current ? "Установлена последняя версия" : ""
            color: page.level ? Style.accent : Style.text
            font.pixelSize: 22
            font.weight: Font.DemiBold
        }
        Text {
            visible: page.current !== ""
            text: page.level && page.next !== page.current ? "Arven " + page.current + " → " + page.next : "Arven " + page.current
            color: Style.muted
            font.pixelSize: 13
        }
        RowLayout {
            spacing: 4
            ArButton { text: "stable"; active: page.channel === "stable"; enabled: !page.busy; onClicked: page.setChannel("stable") }
            ArButton { text: "main"; active: page.channel === "main"; enabled: !page.busy; onClicked: page.setChannel("main") }
            Text {
                Layout.fillWidth: true
                text: page.channel === "main" ? "непроверенные правки, что-то может сломаться" : "только проверенное"
                color: Style.muted
                wrapMode: Text.Wrap
                font.pixelSize: 12
            }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: page.changes
            delegate: Text {
                required property string modelData
                width: ListView.view.width
                text: "• " + modelData
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Style.text
                font.pixelSize: 13
            }
        }
        RowLayout {
            Item { Layout.fillWidth: true }
            ArButton { text: "Проверить снова"; enabled: !page.busy; onClicked: page.refresh() }
            ArButton { text: "Обновить"; primary: true; visible: page.level !== ""; enabled: !page.busy; onClicked: page.update("") }
        }
    }

    // ---------- снимки ----------
    ColumnLayout {
        visible: page.tab === 1
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 10
        Text {
            visible: !page.rollbackOn
            Layout.fillWidth: true
            text: "Откат не включён. Он выбирается при установке, для корня на btrfs."
            wrapMode: Text.Wrap
            color: Style.muted
            font.pixelSize: 14
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: page.rollbackOn ? page.snapshots : []
            delegate: Rectangle {
                id: row
                required property string modelData
                width: ListView.view.width
                height: 48
                radius: Style.radius
                color: Style.card
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    Text {
                        // 2026-12-28_06-30-00_пометка
                        text: row.modelData.slice(0, 10) + "  " + row.modelData.slice(11, 16).replace("-", ":")
                              + "   " + row.modelData.slice(20)
                        color: Style.text
                        font.pixelSize: 14
                        Layout.fillWidth: true
                    }
                    ArButton {
                        text: "Откатить"
                        enabled: !page.busy
                        onClicked: page.ask("Вернуть систему к этому снимку? Файлы в /home останутся. Пароль:",
                                            password => page.snapshot(["rollback", row.modelData], password,
                                                                      "Откат готов. Перезагрузите компьютер."))
                    }
                }
            }
        }
        RowLayout {
            Item { Layout.fillWidth: true }
            ArButton {
                text: "Сделать снимок"
                primary: true
                visible: page.rollbackOn
                enabled: !page.busy
                onClicked: page.ask("Пароль, чтобы сделать снимок:",
                                    password => page.snapshot(["create", "manual"], password, "Снимок сделан"))
            }
        }
    }

    // ---------- пароль ----------
    Rectangle {
        visible: page.pending !== null
        Layout.fillWidth: true
        implicitHeight: prompt.implicitHeight + 24
        radius: Style.radius
        color: Style.card
        ColumnLayout {
            id: prompt
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
            Text { text: page.pendingText; color: Style.text; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true }
            RowLayout {
                ArField {
                    id: password
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    onAccepted: ok.clicked()
                }
                ArButton {
                    id: ok
                    text: "OK"
                    primary: true
                    onClicked: {
                        const done = page.pending, value = password.text
                        password.text = ""
                        page.pending = null
                        done(value)
                    }
                }
                ArButton { text: "Отмена"; onClicked: { password.text = ""; page.pending = null } }
            }
        }
    }

    RowLayout {
        Text {
            text: page.status
            textFormat: Text.PlainText
            color: Style.muted
            font.pixelSize: 13
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        ArButton { text: "Перезагрузить"; visible: page.rebootNeeded; onClicked: reboot.running = true }
    }
}
