//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
//@ pragma IconTheme Papirus-Dark
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "ui"
import "ui/Style.js" as Style

// Окно настроек Arven. Само файлы не пишет: отдаёт JSON в arven-apply,
// а тот проверяет значения и только потом сохраняет.
ShellRoot {
    id: app

    readonly property string root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/arven"
    property var values: ({})
    property bool loaded: false
    property int page: 0
    property string status: ""

    // Новая настройка = одна строка здесь.
    readonly property var pages: [
        { title: "Внешний вид", fields: [
            { path: "desktop.dark", label: "Тёмная тема программ (GTK и Qt), после повторного входа", type: "bool" },
            { path: "desktop.wallpaper", label: "Обои", type: "wallpaper" },
            { path: "desktop.logo", label: "Логотип ARVEN на встроенных обоях", type: "bool" },
            { path: "desktop.background", label: "Цвет фона", type: "color" },
            { path: "windows.rounded", label: "Скруглённые углы окон", type: "bool" },
            { path: "windows.corner_radius", label: "Радиус скругления", type: "int", from: 0, to: 20 },
            { path: "windows.shadow", label: "Тень окон (вместе со скруглением)", type: "bool" },
            { path: "windows.title_height", label: "Высота заголовка", type: "int", from: 16, to: 60 },
            { path: "windows.border_size", label: "Толщина рамки", type: "int", from: 0, to: 12 },
            { path: "windows.active_color", label: "Цвет активного окна", type: "color" },
            { path: "windows.inactive_color", label: "Цвет неактивного окна", type: "color" },
            { path: "windows.font", label: "Шрифт заголовка" },
            { path: "windows.buttons", label: "Кнопки окна" }
        ] },
        { title: "Панель", fields: [
            { path: "panel.mode", label: "Вид: сплошная, по центру, островами", type: "choice", options: ["solid", "center", "islands"] },
            { path: "panel.position", label: "Положение", type: "choice", options: ["bottom", "top"] },
            { path: "panel.height", label: "Высота", type: "int", from: 32, to: 64, step: 2 },
            { path: "panel.left", label: "Виджеты слева" },
            { path: "panel.center", label: "Виджеты по центру" },
            { path: "panel.right", label: "Виджеты справа (launcher dock windows workspaces clock tray volume battery settings power)" }
        ] },
        { title: "Пуск", fields: [
            { path: "launcher.city", label: "Город для погоды" },
            { path: "launcher.media", label: "Плитка «что играет» с cava", type: "bool" },
            { path: "launcher.hidden", label: "Скрытые программы, по имени .desktop-файла на строку", type: "lines" },
            { path: "launcher.face", label: "Аватар (пусто = ~/.face.icon)" },
            { path: "launcher.tiles", label: "Виджеты (порядок меняется перетаскиванием прямо в «Пуске»)", type: "widgets" }
        ] },
        { title: "Поведение", fields: [
            { path: "desktop.hide_empty", label: "Не показывать пустые столы в индикаторе", type: "bool" },
            { path: "desktop.switcher", label: "Индикатор столов вместо анимации переезда", type: "bool" },
            { path: "desktop.switch_ms", label: "Сколько виден индикатор столов, мс", type: "int", from: 150, to: 1500, step: 50 },
            { path: "animations.enabled", label: "Анимации", type: "bool" },
            { path: "animations.duration_ms", label: "Длительность, мс", type: "int", from: 0, to: 1000, step: 10 },
            { path: "desktop.workspaces", label: "Рабочие столы", type: "int", from: 1, to: 9 },
            { path: "keyboard.layouts", label: "Раскладки" },
            { path: "keyboard.switch", label: "Смена раскладки (xkb)" },
            { path: "mouse.accel_profile", label: "Ускорение мыши", type: "choice", options: ["flat", "adaptive"] },
            { path: "mouse.natural_scroll_touchpad", label: "Естественная прокрутка тачпада", type: "bool" }
        ] },
        { title: "Сон", fields: [
            { path: "power.screen_off_min", label: "Гасить экран через, мин (0 = никогда)", type: "int", from: 0, to: 240 },
            { path: "power.lock_min", label: "Блокировать через, мин (0 = никогда)", type: "int", from: 0, to: 240 },
            { path: "power.sleep_min", label: "Усыплять через, мин (0 = никогда)", type: "int", from: 0, to: 480, step: 5 },
            { path: "power.lock_before_sleep", label: "Блокировать перед сном", type: "bool" }
        ] },
        { title: "Wi-Fi", page: "Wifi.qml", fields: [] },
        { title: "Bluetooth", page: "Bluetooth.qml", fields: [] },
        { title: "Программы", fields: [
            { path: "apps.terminal", label: "Терминал" },
            { path: "apps.launcher", label: "Лаунчер (пусто = свой)" },
            { path: "apps.browser", label: "Браузер" },
            { path: "apps.lock", label: "Блокировка" },
            { path: "apps.settings", label: "Настройки (пусто = это окно)" },
            { path: "autostart", label: "Автозапуск, по строке на команду", type: "lines" }
        ] },
        { title: "Клавиши", fields: [
            { path: "keys.terminal", label: "Терминал" },
            { path: "keys.launcher", label: "Лаунчер" },
            { path: "keys.browser", label: "Браузер" },
            { path: "keys.lock", label: "Блокировка" },
            { path: "keys.settings", label: "Настройки" },
            { path: "keys.screenshot", label: "Скриншот области" },
            { path: "keys.screenshot_full", label: "Скриншот экрана" },
            { path: "keys.server", label: "Серверный режим" },
            { path: "keys.close", label: "Закрыть окно" },
            { path: "keys.fullscreen", label: "Во весь экран" },
            { path: "keys.minimize", label: "Свернуть (none = выкл.)" }
        ] }
    ]

    function read(path) {
        return path.split(".").reduce((node, key) => node === undefined ? undefined : node[key], values)
    }

    function write(path, value) {
        const keys = path.split(".")
        const last = keys.pop()
        keys.reduce((node, key) => node[key], values)[last] = value
    }

    // Файл пользователя может быть неполным, поэтому сначала берём значения по умолчанию.
    function merge(base, extra) {
        for (const key in extra) {
            const value = extra[key]
            if (value !== null && typeof value === "object" && !Array.isArray(value) && base[key])
                merge(base[key], value)
            else
                base[key] = value
        }
        return base
    }

    function load() {
        try {
            const base = JSON.parse(defaultsFile.text())
            const user = userFile.text()
            values = user ? merge(base, JSON.parse(user)) : base
            loaded = true
        } catch (error) {
            status = "Не удалось прочитать настройки: " + error
        }
    }

    function apply() {
        status = "Применяю…"
        saver.command = [root + "/bin/arven-apply", "--save", JSON.stringify(values)]
        saver.running = true
    }

    FileView { id: defaultsFile; path: app.root + "/defaults/settings.json"; blockLoading: true }
    FileView { id: userFile; path: app.configDir + "/settings.json"; blockLoading: true; printErrors: false }

    Process {
        id: saver
        stderr: StdioCollector { id: errors }
        onExited: exitCode => app.status = exitCode === 0 ? "Сохранено" : errors.text.trim()
    }

    Component.onCompleted: load()

    FloatingWindow {
        title: "Настройки Arven"
        implicitWidth: 860
        implicitHeight: 600
        color: Style.bg
        onClosed: Qt.quit()

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 200
                color: Style.side

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 4
                    Text {
                        text: "ARVEN"
                        color: Style.accent
                        font.pixelSize: 18
                        font.letterSpacing: 6
                        Layout.margins: 10
                        Layout.bottomMargin: 18
                    }
                    Repeater {
                        model: app.pages
                        ArButton {
                            required property var modelData
                            required property int index
                            text: modelData.title
                            active: app.page === index
                            implicitHeight: 40
                            Layout.fillWidth: true
                            onClicked: app.page = index
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 20
                spacing: 14

                Text {
                    text: app.pages[app.page].title
                    color: Style.text
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                }

                ScrollView {
                    id: scroll
                    visible: !app.pages[app.page].page
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth

                    ColumnLayout {
                        width: scroll.availableWidth
                        spacing: 8
                        Repeater {
                            model: app.loaded ? app.pages[app.page].fields : []
                            Rectangle {
                                id: row
                                required property var modelData
                                readonly property bool tall: ["wallpaper", "lines", "widgets"].indexOf(modelData.type) >= 0
                                Layout.fillWidth: true
                                implicitHeight: content.implicitHeight + 20
                                radius: Style.radius
                                color: Style.card

                                GridLayout {
                                    id: content
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 12
                                    columns: row.tall ? 1 : 2
                                    rowSpacing: 10

                                    Text {
                                        text: row.modelData.label
                                        color: Style.text
                                        font.pixelSize: 14
                                        wrapMode: Text.Wrap
                                        Layout.fillWidth: true
                                    }
                                    Loader {
                                        property var field: row.modelData
                                        Layout.fillWidth: row.tall
                                        Layout.preferredWidth: row.tall ? -1 : (field.type ? implicitWidth : 280)
                                        Layout.alignment: Qt.AlignRight
                                        sourceComponent: ({ int: intField, bool: boolField, lines: linesField, wallpaper: wallpaperField, color: colorField, choice: choiceField, widgets: widgetsField })[field.type] || textField
                                    }
                                }
                            }
                        }
                    }
                }

                // страницы, которые сами всё применяют
                Loader {
                    active: !!app.pages[app.page].page
                    visible: active
                    source: active ? "pages/" + app.pages[app.page].page : ""
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                RowLayout {
                    visible: !app.pages[app.page].page
                    Layout.fillWidth: true
                    Text {
                        text: app.status
                        color: Style.muted
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    ArButton {
                        text: "Применить"
                        primary: true
                        enabled: app.loaded && !saver.running
                        onClicked: app.apply()
                    }
                }
            }
        }
    }

    Component {
        id: widgetsField
        GridLayout {
            id: widgets
            columns: 2
            columnSpacing: 24
            readonly property var names: ({ clock: "Часы", weather: "Погода", system: "RAM, CPU, температура",
                calendar: "Календарь", matrix: "Матрица 0 и 1", server: "Серверный режим", wifi: "Wi-Fi",
                bluetooth: "Bluetooth", disk: "Диск", battery: "Батарея", screenshot: "Скриншот", lock: "Блокировка",
                awake: "Не засыпать (кофе)" })
            Repeater {
                model: Object.keys(widgets.names)
                RowLayout {
                    id: item
                    required property string modelData
                    Layout.fillWidth: true
                    Text { text: widgets.names[item.modelData]; color: Style.text; font.pixelSize: 13; Layout.fillWidth: true }
                    ArSwitch {
                        checked: app.read(field.path).some(tile => tile.type === item.modelData)
                        onToggled: {
                            const rest = app.read(field.path).filter(tile => tile.type !== item.modelData)
                            app.write(field.path, checked ? rest.concat([{ type: item.modelData }]) : rest)
                        }
                    }
                }
            }
        }
    }
    Component {
        id: textField
        ArField {
            text: app.read(field.path)
            onTextEdited: app.write(field.path, text)
        }
    }
    Component {
        id: colorField
        // Кружок показывает цвет, который сейчас вписан.
        Row {
            spacing: 10
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: 14
                // в настройках #RRGGBBAA, а QML ждёт #AARRGGBB
                color: /^#[0-9a-fA-F]{8}$/.test(input.text) ? "#" + input.text.slice(7) + input.text.slice(1, 7) : "transparent"
                border.width: 1
                border.color: Style.muted
            }
            ArField {
                id: input
                width: 130
                text: app.read(field.path)
                onTextEdited: app.write(field.path, text)
            }
        }
    }
    Component {
        id: intField
        ArNumber {
            from: field.from
            to: field.to
            step: field.step || 1
            value: app.read(field.path)
            onEdited: next => app.write(field.path, next)
        }
    }
    Component {
        id: boolField
        ArSwitch {
            checked: app.read(field.path)
            onToggled: app.write(field.path, checked)
        }
    }
    Component {
        id: choiceField
        Row {
            id: choice
            property string current: app.read(field.path)
            spacing: 4
            Repeater {
                model: field.options
                ArButton {
                    required property string modelData
                    text: modelData
                    primary: choice.current === modelData
                    onClicked: {
                        choice.current = modelData
                        app.write(field.path, modelData)
                    }
                }
            }
        }
    }
    Component {
        id: linesField
        ArArea {
            text: app.read(field.path).join("\n")
            onTextChanged: app.write(field.path, text.split("\n").filter(line => line.trim()))
        }
    }
    Component {
        id: wallpaperField
        // Встроенные обои картинками, свои по полному пути.
        ColumnLayout {
            id: picker
            property string current: app.read(field.path)
            spacing: 10

            function choose(name) {
                current = name
                app.write(field.path, name)
            }

            RowLayout {
                spacing: 10
                Repeater {
                    model: ["dusk.png", "hills.png", "paper.png"]
                    Rectangle {
                        id: thumb
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: width * 9 / 16
                        color: "transparent"
                        radius: Style.radius
                        border.width: 2
                        border.color: picker.current === modelData ? Style.accent : "transparent"
                        ClippingRectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: Style.radius - 4
                            color: "transparent"
                            Image {
                                anchors.fill: parent
                                source: "file://" + app.root + "/wallpapers/" + thumb.modelData
                                sourceSize.width: 400
                                fillMode: Image.PreserveAspectCrop
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: picker.choose(thumb.modelData)
                        }
                    }
                }
            }
            ArField {
                Layout.fillWidth: true
                placeholderText: "Свои обои: полный путь к картинке"
                text: picker.current.startsWith("/") || picker.current.startsWith("~") ? picker.current : ""
                onTextEdited: picker.choose(text)
            }
        }
    }
}
