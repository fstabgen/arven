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
    property string tag: ""
    property bool onlyInstalled: false
    property string status: ""

    property string selected: ""        // открытая карточка
    property var facts: ({})

    property string target: ""          // что ставится, удаляется или обновлялось последним
    property string actionKind: ""      // install, remove, update
    property bool installing: installer.running
    property string confirm: ""         // "", "remove", "update"
    property var log: []
    property string askKind: ""         // password, yesno, text
    property string askText: ""
    property string result: ""          // "", ok, failed

    readonly property var categories: items.map(i => i.cat).filter((c, n, all) => all.indexOf(c) === n)
    // частые теги: редкие всё равно находятся поиском
    readonly property var tags: {
        const count = {}
        for (const item of items)
            for (const name of (item.tags || [])) count[name] = (count[name] || 0) + 1
        return Object.keys(count).filter(name => count[name] >= 2)
            .sort((a, b) => count[b] - count[a] || (a < b ? -1 : a > b ? 1 : 0)).slice(0, 24)
    }
    readonly property var shown: {
        const query = search.text.trim().toLowerCase()
        return items.filter(i => {
            if (onlyInstalled && !i.installed) return false
            if (category !== "" && i.cat !== category) return false
            if (tag !== "" && (i.tags || []).indexOf(tag) < 0) return false
            if (query === "") return true
            const haystack = [i.name, i.cat, i.about || "", i.details || "", (i.tags || []).join(" ")].join(" ").toLowerCase()
            return haystack.indexOf(query) >= 0
        })
    }
    readonly property var app: items.find(i => i.name === selected) || null
    readonly property var sources: ({ pacman: "Arch", aur: "AUR", flatpak: "Flatpak", github: "GitHub" })
    readonly property string resultText: result === "ok"
        ? (actionKind === "remove" ? "Удалено" : actionKind === "update" ? "Система обновлена" : "Готово")
        : actionKind === "remove" ? "Не получилось удалить. Возможно, вы отменили ввод пароля или пакет уже удалён."
        : actionKind === "update" ? "Не получилось обновить. Проверьте сеть и пароль."
        : "Не получилось. Если пакет не скачался, сначала обновите систему: sudo pacman -Syu"

    function refresh() {
        if (list.running) return
        status = "Обновляю список…"
        list.running = true
    }

    function open(name) {
        selected = name
        confirm = ""
        facts = {}
        // результаты прошлой операции не должны всплывать в новой карточке
        if (!installer.running) { target = ""; actionKind = ""; result = ""; log = [] }
        lookup.running = false
        lookup.command = [root + "/bin/arven-store", "info", name]
        lookup.running = true
    }

    function back() {
        selected = ""
        confirm = ""
    }

    function start(kind, name) {
        if (installer.running) return
        actionKind = kind
        target = name || ""
        confirm = ""
        log = []
        result = ""
        askKind = ""
        if (kind === "update") installer.command = [root + "/bin/arven-store", "gui", "update"]
        else if (kind === "remove") installer.command = [root + "/bin/arven-store", "gui", "remove", name]
        else installer.command = [root + "/bin/arven-store", "gui", name]
        installer.running = true
    }

    function install(name) { start("install", name) }
    function remove(name) { start("remove", name) }
    function updateAll() { start("update", "") }

    function dismiss() {
        if (installer.running) return
        actionKind = ""
        target = ""
        result = ""
        log = []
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

    // вывод команды: установка, удаление или обновление
    component LogPanel: Rectangle {
        id: logPanel
        property var lines: []
        Layout.fillWidth: true
        radius: Style.radius
        color: Style.side
        ListView {
            anchors.fill: parent
            anchors.margins: 10
            anchors.rightMargin: 2
            clip: true
            model: logPanel.lines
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

    // вопрос от sudo, pacman или yay
    component Ask: Rectangle {
        id: askCard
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
                ArButton { text: "Отменить"; onClicked: { reply.text = ""; store.answer("\x03") } }
            }
        }
    }

    Process {
        id: list
        command: [store.root + "/bin/arven-store", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    store.items = JSON.parse(text)
                    store.status = "Обновлено: " + store.items.length + " программ · "
                        + Qt.formatDateTime(new Date(), "HH:mm")
                } catch (error) {
                    store.status = "Не удалось прочитать список программ"
                }
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0 && store.status === "Обновляю список…")
                store.status = "Не удалось получить список. Проверьте сеть?"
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
        spacing: 8

        RowLayout {
            spacing: 8
            ArField {
                id: search
                Layout.fillWidth: true
                placeholderText: "Найти по названию, категории или тегу…"
            }
            ArButton {
                text: list.running ? "Обновляю…" : "Обновить список"
                enabled: !list.running && !store.installing
                onClicked: store.refresh()
            }
            ArButton {
                text: "Обновить всё"
                enabled: !store.installing
                onClicked: store.confirm = store.confirm === "update" ? "" : "update"
            }
        }
        // подтверждение общего обновления
        Rectangle {
            visible: store.confirm === "update"
            Layout.fillWidth: true
            implicitHeight: confirmRow.implicitHeight + 20
            radius: Style.radius
            color: Style.card
            border.width: 1
            border.color: Style.accent
            RowLayout {
                id: confirmRow
                anchors { fill: parent; margins: 10 }
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: "Обновить систему, flatpak и пакеты AUR? Пароль спросим по ходу."
                    color: Style.text
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
                ArButton {
                    primary: true
                    text: "Обновить"
                    onClicked: store.updateAll()
                }
                ArButton { text: "Отмена"; onClicked: store.confirm = "" }
            }
        }
        RowLayout {
            spacing: 8
            ArButton {
                text: store.onlyInstalled ? "только установленные ✓" : "только установленные"
                active: store.onlyInstalled
                onClicked: store.onlyInstalled = !store.onlyInstalled
            }
            Item { Layout.fillWidth: true }
            Text {
                text: store.items.length ? "показано " + store.shown.length + " из " + store.items.length : ""
                color: Style.muted
                font.pixelSize: 12
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 4
            visible: search.text.trim() === ""
            ArButton { text: "все"; active: store.category === ""; onClicked: store.category = "" }
            Repeater {
                model: store.categories
                ArButton {
                    required property string modelData
                    text: modelData
                    active: store.category === modelData
                    onClicked: store.category = store.category === modelData ? "" : modelData
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 4
            visible: search.text.trim() === "" && store.tags.length > 0
            ArButton { text: "любой тег"; active: store.tag === ""; onClicked: store.tag = "" }
            Repeater {
                model: store.tags
                ArButton {
                    required property string modelData
                    text: "#" + modelData
                    active: store.tag === modelData
                    onClicked: store.tag = store.tag === modelData ? "" : modelData
                }
            }
        }

        // ход общего обновления
        Ask {
            visible: store.actionKind === "update" && store.installing && store.askKind !== ""
        }
        ArButton {
            visible: store.actionKind === "update" && store.installing && store.askKind === ""
            Layout.alignment: Qt.AlignRight
            text: "Отменить обновление"
            onClicked: store.cancel()
        }
        LogPanel {
            visible: store.actionKind === "update" && (store.installing || store.result !== "")
            Layout.fillHeight: true
            Layout.preferredHeight: 140
            Layout.maximumHeight: 160
            lines: store.log
        }
        RowLayout {
            visible: store.actionKind === "update" && !store.installing && store.result !== ""
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: store.resultText
                textFormat: Text.PlainText
                color: store.result === "ok" ? Style.accent : "#E0707A"
                font.pixelSize: 14
                wrapMode: Text.Wrap
            }
            ArButton { text: "Скрыть"; onClicked: store.dismiss() }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.rightMargin: -12      // ползунок стоит правее карточек
            clip: true
            spacing: 6
            visible: store.shown.length > 0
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
                        text: store.installing && store.target === row.modelData.name
                                ? (store.actionKind === "remove" ? "удаляется…" : "ставится…")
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
            visible: store.shown.length === 0 && !list.running
            Layout.alignment: Qt.AlignHCenter
            text: store.items.length === 0 ? "Список пока пуст" : "Ничего не нашлось"
            color: Style.muted
            font.pixelSize: 13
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

        RowLayout {
            spacing: 8
            ArButton { text: "‹ Назад"; onClicked: store.back() }
            Item { Layout.fillWidth: true }
        }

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
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: store.app && store.app.tags ? store.app.tags : []
                        Rectangle {
                            required property string modelData
                            width: tagText.implicitWidth + 16
                            height: 22
                            radius: 11
                            color: Style.soft
                            Text {
                                id: tagText
                                anchors.centerIn: parent
                                text: "#" + parent.modelData
                                color: Style.muted
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
            RowLayout {
                spacing: 8
                Layout.alignment: Qt.AlignTop
                ArButton {
                    visible: !!store.app && store.app.installed && !(card.mine && store.installing)
                    text: "Удалить"
                    onClicked: store.confirm = "remove"
                }
                ArButton {
                    primary: enabled
                    enabled: !!store.app && !store.app.installed && !store.installing
                    text: card.mine && store.installing
                            ? (store.actionKind === "remove" ? "Удаляется…" : "Ставится…")
                        : store.app && store.app.installed ? "Установлено"
                        : store.installing ? "Идёт другая операция" : "Установить"
                    onClicked: store.install(store.selected)
                }
            }
        }
        // подтверждение удаления
        Rectangle {
            visible: store.confirm === "remove"
            Layout.fillWidth: true
            implicitHeight: removeRow.implicitHeight + 20
            radius: Style.radius
            color: Style.card
            border.width: 1
            border.color: "#E0707A"
            RowLayout {
                id: removeRow
                anchors { fill: parent; margins: 10 }
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: "Удалить «" + store.selected + "»? Настройки программы останутся."
                    color: Style.text
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
                ArButton {
                    primary: true
                    text: "Удалить"
                    onClicked: store.remove(store.selected)
                }
                ArButton { text: "Отмена"; onClicked: store.confirm = "" }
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

        // ход установки или удаления
        LogPanel {
            visible: card.mine && (store.installing || store.result !== "")
            Layout.fillHeight: true
            lines: store.log
        }
        Item { Layout.fillHeight: true; visible: !(card.mine && (store.installing || store.result !== "")) }
        ArButton {
            visible: card.mine && store.installing && store.askKind === ""
            Layout.alignment: Qt.AlignRight
            text: store.actionKind === "remove" ? "Отменить удаление" : "Отменить установку"
            onClicked: store.cancel()
        }

        Ask {
            visible: card.mine && store.installing && store.askKind !== ""
        }
        Text {
            visible: card.mine && store.result !== ""
            text: store.resultText
            color: store.result === "ok" ? Style.accent : "#E0707A"
            font.pixelSize: 14
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
