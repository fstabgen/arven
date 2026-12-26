import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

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
            { path: "desktop.wallpaper", label: "Обои", type: "wallpaper" },
            { path: "desktop.background", label: "Цвет фона (#RRGGBBAA)" },
            { path: "windows.title_height", label: "Высота заголовка", type: "int", from: 16, to: 60 },
            { path: "windows.border_size", label: "Толщина рамки", type: "int", from: 0, to: 12 },
            { path: "windows.active_color", label: "Цвет активного окна" },
            { path: "windows.inactive_color", label: "Цвет неактивного окна" },
            { path: "windows.font", label: "Шрифт заголовка" },
            { path: "windows.buttons", label: "Кнопки окна" }
        ] },
        { title: "Поведение", fields: [
            { path: "animations.enabled", label: "Анимации", type: "bool" },
            { path: "animations.duration_ms", label: "Длительность, мс", type: "int", from: 0, to: 1000 },
            { path: "desktop.workspaces", label: "Рабочие столы", type: "int", from: 1, to: 9 },
            { path: "keyboard.layouts", label: "Раскладки" },
            { path: "keyboard.switch", label: "Смена раскладки (xkb)" },
            { path: "mouse.accel_profile", label: "Ускорение мыши (flat/adaptive)" },
            { path: "mouse.natural_scroll_touchpad", label: "Естественная прокрутка тачпада", type: "bool" }
        ] },
        { title: "Программы", fields: [
            { path: "apps.terminal", label: "Терминал" },
            { path: "apps.launcher", label: "Лаунчер" },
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
        implicitWidth: 760
        implicitHeight: 560
        color: "#1E222A"
        onClosed: Qt.quit()

        RowLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 16

            ColumnLayout {
                Layout.fillHeight: true
                Layout.preferredWidth: 150
                Repeater {
                    model: app.pages
                    Button {
                        required property var modelData
                        required property int index
                        text: modelData.title
                        highlighted: app.page === index
                        Layout.fillWidth: true
                        onClicked: app.page = index
                    }
                }
                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ScrollView {
                    id: scroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth

                    ColumnLayout {
                        width: scroll.availableWidth
                        spacing: 10
                        Repeater {
                            model: app.loaded ? app.pages[app.page].fields : []
                            RowLayout {
                                id: row
                                required property var modelData
                                Layout.fillWidth: true

                                Label {
                                    text: row.modelData.label
                                    color: "#D8DEE9"
                                    wrapMode: Text.Wrap
                                    Layout.preferredWidth: 230
                                }
                                Loader {
                                    Layout.fillWidth: true
                                    property var field: row.modelData
                                    sourceComponent: ({ int: intField, bool: boolField, lines: linesField, wallpaper: wallpaperField })[field.type] || textField
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: app.status
                        color: "#D8DEE9"
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    Button {
                        text: "Применить"
                        enabled: app.loaded && !saver.running
                        onClicked: app.apply()
                    }
                }
            }
        }
    }

    Component {
        id: textField
        TextField {
            text: app.read(field.path)
            onTextEdited: app.write(field.path, text)
        }
    }
    Component {
        id: intField
        SpinBox {
            from: field.from
            to: field.to
            editable: true
            value: app.read(field.path)
            onValueModified: app.write(field.path, value)
        }
    }
    Component {
        id: boolField
        Switch {
            checked: app.read(field.path)
            onToggled: app.write(field.path, checked)
        }
    }
    Component {
        id: linesField
        TextArea {
            text: app.read(field.path).join("\n")
            onTextChanged: app.write(field.path, text.split("\n").filter(line => line.trim()))
        }
    }
    Component {
        id: wallpaperField
        // Можно выбрать встроенные обои или вписать полный путь к своим.
        ComboBox {
            editable: true
            model: ["dusk.png", "hills.png", "paper.png"]
            Component.onCompleted: {
                const current = app.read(field.path)
                currentIndex = model.indexOf(current)
                editText = current
            }
            onEditTextChanged: if (activeFocus || pressed) app.write(field.path, editText)
            onActivated: app.write(field.path, currentText)
        }
    }
}
