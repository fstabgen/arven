import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import "ui"

// Магазин: список программ установщика, карточка программы и установка прямо в ней.
// Вопросы sudo, pacman и yay приходят из «arven-store gui», ответы уходят ему на вход.
Item {
    id: store

    property string root
    property var items: []
    property string category: ""
    property string status: ""

    property string selected: ""        // открытая карточка
    property var facts: ({})

    property string target: ""          // что ставится или ставилось последним
    property bool installing: installer.running
    property var log: []
    property string askKind: ""         // password, yesno, text
    property string askText: ""
    property string result: ""          // "", ok, failed

    readonly property var categories: items.map(i => i.cat).filter((c, n, all) => all.indexOf(c) === n)
    readonly property var shown: {
        const query = search.text.trim().toLowerCase()
        return items.filter(i => query ? (i.name + " " + i.about).toLowerCase().indexOf(query) >= 0
                                       : category === "" || i.cat === category)
    }
    readonly property var app: items.find(i => i.name === selected) || null
    readonly property var sources: ({ pacman: "Arch", aur: "AUR", flatpak: "Flatpak", github: "GitHub" })

    function refresh() { list.running = true }

    function open(name) {
        selected = name
        facts = {}
        lookup.running = false
        lookup.command = [root + "/bin/arven-store", "info", name]
        lookup.running = true
    }

    function install(name) {
        if (installer.running) return
        target = name
        log = []
        result = ""
        askKind = ""
        installer.command = [root + "/bin/arven-store", "gui", name]
        installer.running = true
    }

    function answer(text) {
        askKind = ""
        installer.write(text + "\n")
    }

    // прервать можно и без вопроса: если программа чего-то ждёт молча, это единственный выход
    function cancel() {
        askKind = ""
        installer.write("\x03\n")
    }

    function receive(line) {
        let message
        try { message = JSON.parse(line) } catch (error) { return }
        if (message.t === "line") {
            log = log.concat([message.s]).slice(-200)
        } else if (message.t === "ask") {
            askKind = message.kind
            askText = message.s
        } else if (message.t === "done") {
            result = message.ok ? "ok" : "failed"
            askKind = ""
        }
    }

    // значок из темы, а если его там нет — первая буква названия
    component AppIcon: Item {
        id: badge
        property var app
        property int size: 36
        implicitWidth: size
        implicitHeight: size
        Image {
            id: picture
            anchors.fill: parent
            source: badge.app && badge.app.icon ? "file://" + badge.app.icon : ""
            sourceSize: Qt.size(badge.size * 2, badge.size * 2)
            asynchronous: true
        }
        Rectangle {
            anchors.fill: parent
            visible: picture.status !== Image.Ready
            radius: Style.radius
            color: Style.side
            Text {
                anchors.centerIn: parent
                text: badge.app ? badge.app.name.charAt(0).toUpperCase() : ""
                color: Style.muted
                font.pixelSize: badge.size * 0.45
                font.weight: Font.DemiBold
            }
        }
    }

    Process {
        id: list
        command: [store.root + "/bin/arven-store", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { store.items = JSON.parse(text) } catch (error) { store.status = "Не удалось прочитать список программ" }
            }
        }
    }
    Process {
        id: lookup
        stdout: StdioCollector {
            onStreamFinished: { try { store.facts = JSON.parse(text) } catch (error) { store.facts = {} } }
        }
    }
    Process {
        id: installer
        stdinEnabled: true
        stdout: SplitParser { onRead: line => store.receive(line) }
        onExited: exitCode => {
            if (store.result === "") store.result = exitCode === 0 ? "ok" : "failed"
            store.askKind = ""
            store.refresh()
        }
    }

    Component.onCompleted: refresh()

    // ---------- список ----------
    ColumnLayout {
        anchors.fill: parent
        visible: store.selected === ""
        spacing: 10

        ArField {
            id: search
            Layout.fillWidth: true
            placeholderText: "Найти программу…"
        }
        Flow {
            Layout.fillWidth: true
            spacing: 4
            visible: search.text === ""
            ArButton { text: "все"; active: store.category === ""; onClicked: store.category = "" }
            Repeater {
                model: store.categories
                ArButton {
                    required property string modelData
                    text: modelData
                    active: store.category === modelData
                    onClicked: store.category = modelData
                }
            }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.rightMargin: -12      // ползунок стоит правее карточек
            clip: true
            spacing: 6
            model: store.shown
            ScrollBar.vertical: ArScrollBar {}
            delegate: Rectangle {
                id: row
                required property var modelData
                width: ListView.view.width - 12
                height: 56
                radius: Style.radius
                color: over.containsMouse ? Style.hover : Style.card
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10
                    AppIcon {
                        app: row.modelData
                        size: 36
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { text: row.modelData.name; color: Style.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text {
                            text: store.sources[row.modelData.source] + " · " + row.modelData.about
                            color: Style.muted
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                    Text {
                        text: store.installing && store.target === row.modelData.name ? "ставится…"
                            : row.modelData.installed ? "Установлено" : "›"
                        color: row.modelData.installed ? Style.muted : Style.accent
                        font.pixelSize: text === "›" ? 22 : 13
                    }
                }
                MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: store.open(row.modelData.name)
                }
            }
        }
        Text {
            visible: store.status !== ""
            text: store.status
            color: Style.muted
            font.pixelSize: 13
        }
    }

    // ---------- карточка ----------
    ColumnLayout {
        id: card
        anchors.fill: parent
        visible: store.selected !== ""
        spacing: 10

        readonly property bool mine: store.target === store.selected

        ArButton { text: "‹ Назад"; onClicked: store.selected = "" }

        RowLayout {
            spacing: 12
            AppIcon {
                app: store.app
                size: 64
                Layout.alignment: Qt.AlignTop
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { text: store.selected; color: Style.text; font.pixelSize: 26; font.weight: Font.DemiBold }
                Text {
                    text: store.app ? store.sources[store.app.source] + " · " + store.app.cat + " · " + store.app.about : ""
                    color: Style.muted
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
            ArButton {
                primary: enabled
                enabled: !!store.app && !store.app.installed && !store.installing
                text: card.mine && store.installing ? "Ставится…"
                    : store.app && store.app.installed ? "Установлено"
                    : store.installing ? "Ставится другая" : "Установить"
                onClicked: store.install(store.selected)
            }
        }
        Text {
            text: store.app ? store.app.details : ""
            color: Style.text
            font.pixelSize: 14
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Text {
            text: Object.keys(store.facts).map(key => key + ": " + store.facts[key]).join("   ·   ")
            visible: text !== ""
            textFormat: Text.PlainText
            color: Style.muted
            font.pixelSize: 12
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        RowLayout {
            visible: !!store.app && store.app.source === "aur"
            Text {
                text: "Пакет из AUR собран не в Arch."
                color: Style.muted
                font.pixelSize: 12
            }
            ArButton {
                text: "Посмотреть PKGBUILD"
                onClicked: Qt.openUrlExternally("https://aur.archlinux.org/packages/" + store.app.packages[0])
            }
        }

        // ход установки
        Rectangle {
            visible: card.mine && (store.installing || store.result !== "")
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Style.radius
            color: Style.side
            ListView {
                anchors.fill: parent
                anchors.margins: 10
                anchors.rightMargin: 2
                clip: true
                model: store.log
                onCountChanged: Qt.callLater(positionViewAtEnd)
                ScrollBar.vertical: ArScrollBar {}
                delegate: Text {
                    required property string modelData
                    width: ListView.view.width - 12
                    text: modelData
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    color: Style.muted
                    font.family: "JetBrains Mono"
                    font.pixelSize: 12
                }
            }
        }
        Item { Layout.fillHeight: true; visible: !(card.mine && (store.installing || store.result !== "")) }
        ArButton {
            visible: card.mine && store.installing && store.askKind === ""
            Layout.alignment: Qt.AlignRight
            text: "Отменить установку"
            onClicked: store.cancel()
        }

        // вопрос от sudo, pacman или yay
        Rectangle {
            visible: card.mine && store.installing && store.askKind !== ""
            Layout.fillWidth: true
            implicitHeight: prompt.implicitHeight + 24
            radius: Style.radius
            color: Style.card
            border.width: 1
            border.color: Style.accent
            ColumnLayout {
                id: prompt
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                Text {
                    // sudo сам говорит, что пароль не подошёл, и спрашивает снова
                    readonly property bool wrong: /try again|попробуйте/i.test(store.log.slice(-2).join(" "))
                    text: store.askKind !== "password" ? store.askText
                        : wrong ? "Неверный пароль, попробуйте ещё раз" : "Введите пароль, чтобы продолжить"
                    textFormat: Text.PlainText
                    color: Style.text
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                RowLayout {
                    ArField {
                        id: reply
                        visible: store.askKind !== "yesno"
                        Layout.fillWidth: true
                        echoMode: store.askKind === "password" ? TextInput.Password : TextInput.Normal
                        placeholderText: store.askKind === "password" ? "пароль" : "ответ (пусто — по умолчанию)"
                        onAccepted: send.clicked()
                    }
                    Item { Layout.fillWidth: true; visible: store.askKind === "yesno" }
                    ArButton {
                        id: send
                        visible: store.askKind !== "yesno"
                        primary: true
                        text: "OK"
                        onClicked: { const value = reply.text; reply.text = ""; store.answer(value) }
                    }
                    ArButton { visible: store.askKind === "yesno"; primary: true; text: "Да"; onClicked: store.answer("y") }
                    ArButton { visible: store.askKind === "yesno"; text: "Нет"; onClicked: store.answer("n") }
                    ArButton { text: "Отменить установку"; onClicked: { reply.text = ""; store.answer("\x03") } }
                }
            }
        }
        Text {
            visible: card.mine && store.result !== ""
            text: store.result === "ok" ? "Готово" : "Не получилось. Если пакет не скачался, сначала обновите систему: sudo pacman -Syu"
            color: store.result === "ok" ? Style.accent : "#E0707A"
            font.pixelSize: 14
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
