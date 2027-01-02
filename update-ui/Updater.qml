import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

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
    property bool working: action.running || store.installing || ritual.stage === "filling" || ritual.stage === "burst"

    property string current: ""
    property string next: ""
    property string level: ""
    property var changes: []
    property string channel: ""
    // предлагаемая версия старее установленной: так бывает после перехода с main на stable
    readonly property bool goingBack: !updated && level !== "" && older(next, current)
    property color runTint: Style.gold       // цвет идущего сейчас обновления

    property bool rollbackOn: false
    property var snapshots: []
    property int picked: 0              // выбранный снимок, 0 — самый новый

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

    // вывод команд для фона; пароль сюда не попадает: он уходит только на вход sudo
    property bool showLog: false
    property var errorLines: []
    readonly property string errorText: errorLines.slice(-8).join("\n").trim()

    ListModel { id: journal }

    function log(line) {
        journal.append({ line: line })
        if (journal.count > 200) journal.remove(0)
    }

    function refresh() {
        check.running = true
        mounted.running = true
    }

    function older(a, b) {
        const left = a.split("."), right = b.split(".")
        for (let i = 0; i < Math.max(left.length, right.length); i++) {
            const difference = Number(left[i] || 0) - Number(right[i] || 0)
            if (difference !== 0) return difference < 0
        }
        return false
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
        errorLines = []
        // у обёртки с sh в лог идёт только сама команда
        const shown = argv[0] === "sh" ? argv.slice(4) : argv
        log("$ " + shown.map(part => part.replace(/^.*\//, "") || "''").join(" "))
        action.running = true
    }

    function begin() {
        runTint = goingBack ? Style.calm : Style.gold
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
        if (needsPassword) ask("Нужно доставить пакеты. Введите пароль:", update)
        else update("")
    }

    function update(password) {
        begin()
        action.reboot = false
        run([root + "/bin/arven-update", "--gui"], password, code => {
            if (code === 3 || code === 4) {
                filling = false
                ask(code === 4 ? "Неверный пароль. Попробуйте ещё раз:" : "Нужно доставить пакеты. Введите пароль:", update)
                return
            }
            if (code === 0) finish(action.reboot)
            else fail("Не получилось: " + page.errorText)
        })
    }

    // конфиги и вход заново; программы и система остаются как есть
    function reinstall(password) {
        begin()
        run([root + "/bin/arven-reinstall", "--gui"], password, code => {
            if (code === 3 || code === 4) {
                filling = false
                ask(code === 4 ? "Неверный пароль. Попробуйте ещё раз:"
                    : "Конфиги вернутся к стандартным, старые сохранятся в копии. Введите пароль:", reinstall)
                return
            }
            if (code === 0) finish(true)
            else fail("Не получилось: " + page.errorText)
        })
    }

    function press() {
        if (wantsReboot) reboot.running = true
        else if (level !== "" && !updated) start()
        else { updated = false; refresh() }
    }

    Timer {
        id: settle
        interval: 900
        onTriggered: {
            page.filling = false
            page.updated = true
            page.level = ""
            check.running = true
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

    Process {
        id: check
        command: [page.root + "/bin/arven-update", "--status"]
        stdout: StdioCollector { onStreamFinished: page.parse(text) }
        stderr: SplitParser { onRead: line => page.log(line) }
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
        stdout: StdioCollector { onStreamFinished: { page.snapshots = text.split("\n").filter(name => name); page.picked = 0 } }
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
                else page.log(line)
            }
        }
        onStarted: {
            write(page.secret + "\n")
            page.secret = ""
        }
        stderr: SplitParser {
            onRead: line => {
                page.errorLines.push(line)
                page.errorLines = page.errorLines.slice(-8)
                page.log(line)
            }
        }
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
        tint: page.runTint
    }

    ListView {
        id: feed
        anchors { fill: parent; leftMargin: 20; rightMargin: 20; topMargin: 64; bottomMargin: 12 }
        visible: opacity > 0
        opacity: page.showLog ? 0.55 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        interactive: false
        clip: true
        model: journal
        // свежие строки прижаты к низу
        verticalLayoutDirection: ListView.TopToBottom
        onCountChanged: Qt.callLater(positionViewAtEnd)
        onHeightChanged: Qt.callLater(positionViewAtEnd)
        header: Item { width: 1; height: Math.max(0, feed.height - journal.count * 17) }
        delegate: Text {
            required property string line
            width: ListView.view.width
            height: 17
            text: line
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: "monospace"
            font.pixelSize: 12
            color: flood.amount > 0.5 ? Style.dark : Style.muted
        }
    }

    ColumnLayout {
    anchors.fill: parent
    anchors.margins: 20
    spacing: 12

    // вкладки делят ширину окна поровну
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        component Tab: ArButton {
            required property int number
            // во время обновления вкладки прячутся, а кнопка логов остаётся
            opacity: 1 - flood.amount
            enabled: !page.filling
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            active: page.tab === number
            onClicked: page.tab = number
        }
        Tab { text: "Обновления"; number: 0 }
        Tab { text: "Снимки"; number: 1; visible: page.rollbackOn }
        Tab { text: "Магазин"; number: 2 }
        // логи: листок со строчками
        ArButton {
            id: logs
            implicitWidth: 36
            leftPadding: 0
            rightPadding: 0
            active: page.showLog
            onClicked: page.showLog = !page.showLog
            ToolTip.visible: hovered
            ToolTip.delay: 500
            ToolTip.text: "логи"
            contentItem: Item {
                Rectangle {
                    id: sheet
                    readonly property color ink: page.showLog ? Style.accent
                        : flood.amount > 0.5 ? Style.dark : Style.text
                    anchors.centerIn: parent
                    width: 16
                    height: 19
                    radius: 3
                    color: "transparent"
                    border { width: 2; color: ink }
                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Repeater {
                            model: 3
                            Rectangle { required property int index; width: index === 2 ? 5 : 8; height: 2; color: sheet.ink }
                        }
                    }
                }
            }
        }
    }
    // ветка обновлений — в правом углу под вкладками; reinstall нужен и без сети
    Drop {
        visible: page.tab === 0
        enabled: !page.busy
        opacity: 1 - flood.amount
        Layout.alignment: Qt.AlignRight
        z: 2
        options: ["stable", "main", "reinstall"]
        value: page.channel || "ветка"
        onPicked: name => {
            page.updated = false
            // пустой пароль: скрипт вернёт код 3, и окно спросит настоящий
            if (name === "reinstall") page.reinstall("")
            else page.setChannel(name)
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
                : page.goingBack ? "Вернуться на стабильную " + page.next + "?"
                : page.level ? "Доступно " + page.level + " обновление"
                : page.updated ? "Обновлено"
                : page.current ? "Установлена последняя версия" : ""
            color: page.goingBack ? Style.calm : page.level ? Style.gold : Style.text
            font.pixelSize: 22
            font.weight: Font.DemiBold
        }
        Text {
            opacity: 1 - flood.amount
            Layout.alignment: Qt.AlignHCenter
            visible: page.current !== ""
            text: page.goingBack ? "Правки из main пропадут, настройки останутся"
                : page.level && page.next !== page.current ? "Arven " + page.current + " → " + page.next : "Arven " + page.current
            color: Style.muted
            font.pixelSize: 13
        }
        Orb {
            id: orb
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 34
            Layout.bottomMargin: 34
            enabled_: !check.running
            tint: page.filling ? page.runTint : page.goingBack ? Style.calm : Style.gold
            mode: page.filling ? "filling" : page.wantsReboot ? "reboot" : page.goingBack ? "back"
                : page.level && !page.updated ? "ready" : "idle"
            level: page.progress
            label: page.filling ? Math.round(page.progress * 100) + "%"
                 : page.wantsReboot ? "Перезагрузить"
                 : page.goingBack ? "Вернуться"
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
            visible: page.level !== "" && !page.goingBack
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
        // держит колонку во всю ширину, когда списка изменений нет
        Item { Layout.fillWidth: true; Layout.fillHeight: true; visible: page.level === "" || page.goingBack }
    }

    // ---------- снимки ----------
    ColumnLayout {
        visible: page.tab === 1
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 10
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: page.snapshots
            delegate: Rectangle {
                id: row
                required property string modelData
                required property int index
                readonly property bool here: page.picked === index
                width: ListView.view.width
                height: 48
                radius: Style.radius
                color: here ? Style.card : "transparent"
                border.width: here ? 1 : 0
                border.color: Style.danger
                Text {
                    // 2026-12-28_06-30-00_пометка
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    text: row.modelData.slice(0, 10) + "  " + row.modelData.slice(11, 16).replace("-", ":")
                          + "   " + row.modelData.slice(20)
                    textFormat: Text.PlainText
                    color: row.here ? Style.text : Style.muted
                    font.pixelSize: 14
                }
                MouseArea { anchors.fill: parent; onClicked: page.picked = row.index }
            }
        }
        Text {
            visible: page.snapshots.length === 0
            Layout.alignment: Qt.AlignHCenter
            text: "снимков пока нет"
            color: Style.muted
            font.pixelSize: 13
        }
        RowLayout {
            spacing: 10
            component Big: Rectangle {
                id: big
                property string label
                property color tint
                signal clicked()
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 52
                radius: 16
                color: over.containsMouse ? Qt.lighter(tint, 1.08) : tint
                opacity: enabled ? 1 : 0.4
                scale: over.pressed ? 0.97 : 1
                Behavior on scale { NumberAnimation { duration: 100 } }
                Text { anchors.centerIn: parent; text: big.label; color: Style.dark; font.pixelSize: 16; font.weight: Font.DemiBold }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: big.clicked() }
            }
            Big {
                id: back
                label: "откатить"
                tint: Style.danger
                enabled: !page.busy && page.snapshots.length > 0
                onClicked: ritual.open("rollback", back, page.snapshots[page.picked])
            }
            Big {
                id: shoot
                label: "сделать снимок"
                tint: Style.fresh
                enabled: !page.busy
                onClicked: ritual.open("create", shoot)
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

    // только копия из /usr/local/bin: её не может подменить обычный пользователь
    Ritual {
        id: ritual
        anchors.fill: parent
        runner: page.run
        complaint: () => page.errorText
        onRolledBack: page.rebootNeeded = true
        onReboot: reboot.running = true
        onFinished: page.refresh()
    }
}
