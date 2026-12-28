import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"
import "ui/Style.js" as Style

// Обновления Arven и снимки системы. Всё с правами root идёт через sudo:
// пароль передаётся только на вход программы.
Item {
    id: page

    property string root
    // «Arven Store» в «Пуске» открывает окно сразу на магазине
    property int tab: Quickshell.env("ARVEN_TAB") === "store" ? 2 : 0
    property string status: ""
    property bool busy: check.running || action.running
    // идёт то, что нельзя обрывать
    property bool working: action.running || store.installing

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
    property bool needsPassword: false

    // ход обновления: filling — идёт, progress сейчас, ceiling — докуда можно ползти
    property bool filling: false
    property real progress: 0
    property real ceiling: 0
    property bool updated: false
    property bool wantsReboot: false
    property bool demo: false           // анимации крутят кнопки из Debug.qml, ничего не ставится

    function refresh() {
        check.running = true
        mounted.running = true
    }

    function parse(text) {
        const found = { channel: "", current: "", next: "", level: "", changes: [], password: false }
        for (const line of text.split("\n")) {
            const at = line.indexOf("=")
            const key = line.slice(0, at), value = line.slice(at + 1)
            if (key === "channel") found.channel = value
            else if (key === "current") found.current = value
            else if (key === "new") found.next = value
            else if (key === "level") found.level = value
            else if (key === "change") found.changes.push(value)
            else if (key === "password") found.password = true
        }
        channel = found.channel
        current = found.current
        next = found.next
        level = found.level
        changes = found.changes
        needsPassword = found.password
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

    function begin() {
        status = ""
        updated = false
        wantsReboot = false
        progress = 0.02
        ceiling = 0.12
        filling = true
    }

    function advance(now, limit) {
        progress = Math.max(progress, now)
        ceiling = Math.max(limit, progress)
    }

    // жидкость долилась — даём это увидеть и втягиваем цвет обратно
    function finish(reboot) {
        progress = 1
        ceiling = 1
        wantsReboot = reboot
        settle.restart()
    }

    function fail(message) {
        filling = false
        status = message
    }

    function start() {
        if (demo) begin()
        else if (needsPassword) ask("Нужно доставить пакеты. Введите пароль:", update)
        else update("")
    }

    function update(password) {
        begin()
        action.reboot = false
        run([root + "/bin/arven-update", "--gui"], password, code => {
            if (code === 3) {
                filling = false
                ask("Нужно доставить пакеты. Введите пароль:", update)
                return
            }
            if (code === 0) finish(action.reboot)
            else fail("Не получилось: " + errors.text.trim())
        })
    }

    function press() {
        if (wantsReboot) { if (!demo) reboot.running = true }
        else if (level !== "" && !updated) start()
        else if (!demo) { updated = false; refresh() }
    }

    function test(name) {
        demo = true
        if (name === "сброс") {
            demo = false
            filling = updated = wantsReboot = false
            status = ""
            refresh()
        } else if (name === "нет обновления") {
            filling = updated = wantsReboot = false
            level = ""
        } else if (name === "есть обновление") {
            filling = updated = wantsReboot = false
            level = "тестовое"
            next = "99.9"
            changes = ["проверка анимаций"]
        } else if (name === "запуск") begin()
        else if (name === "+15%" && filling) advance(progress + 0.15, Math.min(1, progress + 0.2))
        else if (name === "конец" && filling) finish(false)
        else if (name === "конец с перезагрузкой" && filling) finish(true)
        else if (name === "ошибка" && filling) fail("Не получилось: это проверка")
    }

    Timer {
        id: settle
        interval: 900
        onTriggered: {
            page.filling = false
            page.updated = true
            page.level = ""
            if (!page.demo) check.running = true
        }
    }
    Timer {
        interval: 120
        repeat: true
        running: page.filling
        onTriggered: page.progress += (page.ceiling - page.progress) * 0.012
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
        property bool reboot: false
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const step = /^progress=(\d+) (\d+)$/.exec(line)
                if (step) page.advance(step[1] / 100, step[2] / 100)
                else if (line === "reboot=1") action.reboot = true
            }
        }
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

    Flood {
        id: flood
        anchors.fill: parent
        source: orb
        on: page.filling
    }

    ColumnLayout {
    anchors.fill: parent
    anchors.margins: 20
    spacing: 12

    RowLayout {
        opacity: 1 - flood.amount
        enabled: !page.filling
        z: 2
        ArButton { text: "Обновления"; active: page.tab === 0; onClicked: page.tab = 0 }
        ArButton { text: "Снимки"; active: page.tab === 1; onClicked: page.tab = 1 }
        ArButton { text: "Магазин"; active: page.tab === 2; onClicked: page.tab = 2 }
        Item { Layout.fillWidth: true }
        Drop {
            visible: page.tab === 0 && page.channel !== ""
            enabled: !page.busy
            options: ["stable", "main"]
            value: page.channel
            onPicked: name => { page.updated = false; page.setChannel(name) }
        }
    }

    Store {
        id: store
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
        spacing: 8
        Text {
            opacity: 1 - flood.amount
            Layout.alignment: Qt.AlignHCenter
            text: check.running ? "Ищу обновления…"
                : page.wantsReboot ? "Нужна перезагрузка"
                : page.level ? "Доступно " + page.level + " обновление"
                : page.updated ? "Обновлено"
                : page.current ? "Установлена последняя версия" : ""
            color: page.level ? Style.accent : Style.text
            font.pixelSize: 22
            font.weight: Font.DemiBold
        }
        Text {
            opacity: 1 - flood.amount
            Layout.alignment: Qt.AlignHCenter
            visible: page.current !== ""
            text: page.level && page.next !== page.current ? "Arven " + page.current + " → " + page.next : "Arven " + page.current
            color: Style.muted
            font.pixelSize: 13
        }
        Orb {
            id: orb
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 34
            Layout.bottomMargin: 34
            enabled_: !check.running
            mode: page.filling ? "filling" : page.wantsReboot ? "reboot" : page.level && !page.updated ? "ready" : "idle"
            level: page.progress
            label: page.filling ? Math.round(page.progress * 100) + "%"
                 : page.wantsReboot ? "Перезагрузить"
                 : page.level && !page.updated ? "Обновить"
                 : check.running ? "…" : "Проверить"
            onClicked: page.press()
        }
        ListView {
            opacity: 1 - flood.amount
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: page.changes
            visible: page.level !== ""
            delegate: Text {
                required property string modelData
                width: ListView.view.width
                text: "• " + modelData
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Style.text
                font.pixelSize: 13
            }
        }
        Item { Layout.fillHeight: true; visible: page.level === "" }
        // тестовая панель: только в ветке main
        Loader {
            Layout.fillWidth: true
            source: page.channel === "main" ? "Debug.qml" : ""
            onLoaded: item.page = page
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
        opacity: 1 - flood.amount
        Text {
            text: page.status
            textFormat: Text.PlainText
            color: Style.muted
            font.pixelSize: 13
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        ArButton { text: "Перезагрузить"; visible: page.rebootNeeded && page.tab === 1; onClicked: reboot.running = true }
    }
    }
}
