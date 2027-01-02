//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
//@ pragma IconTheme Papirus-Dark
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "ui"

// Окно настроек Arven. Само файлы не пишет: отдаёт JSON в arven-apply,
// а тот проверяет значения и только потом сохраняет.
ShellRoot {
    id: app

    readonly property string root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/arven"
    property var values: ({})
    property bool loaded: false
    property int page: 0

    // ---- поиск ----
    property string query: ""
    property string find: ""         // настройка, к которой надо прокрутить
    // у этих разделов нет списка настроек, поэтому ищутся по словам
    readonly property var keywords: ({
        "NewYear.qml": "новогоднее оформление снег снеговик гирлянда шапка метель елка плитки праздник зима",
        "System.qml": "о компьютере версия обновление процессор память диск ядро экспорт импорт сохранить загрузить настройки файл",
        "Cursor.qml": "мышь указатель тема размер bibata",
        "Displays.qml": "монитор разрешение масштаб частота герцы ночной свет",
        "Sound.qml": "громкость микрофон динамики наушники события звук уведомления не беспокоить тихие приложения расписание",
        "Appearance.qml": "значки иконки тема шрифт шрифты интерфейс papirus масштаб размер шрифта",
        "Горячие клавиши": "горячие клавиши сочетания клавиатура шорткаты клавиши звук яркость сетка окна пресеты ocr текст",
        "Autostart.qml": "автозапуск автозагрузка запуск при входе команды буфер обмена",
        "Printers.qml": "принтеры печать cups принтер сканер",
        "Wifi.qml": "вайфай сеть интернет пароль",
        "Bluetooth.qml": "блютуз наушники мышь устройства"
    })
    function plain(text) { return String(text || "").toLowerCase().replace(/ё/g, "е") }
    readonly property var results: {
        const needle = plain(query).trim(), found = []
        if (!needle) return found
        pages.forEach((item, index) => {
            if (plain(item.title + " " + (keywords[item.page || item.title] || "")).includes(needle))
                found.push({ page: index, path: "", title: item.title, where: item.category })
            for (const field of item.fields)
                if (plain(field.label + " " + (field.group || "")).includes(needle))
                    found.push({ page: index, path: field.path, title: field.label, where: item.title })
        })
        return found.slice(0, 20)
    }
    function open(result) {
        if (!result || locked) return
        find = result.path
        page = result.page
        query = ""
    }
    property string status: ""
    property bool locked: false     // страница ждёт подтверждения

    // Новая настройка = одна строка здесь. group — заголовок блока.
    readonly property var pages: [
        { category: "Arven", title: "Система", icon: "M3 4h18v12H3zM8 20h8M12 16v4", page: "System.qml", fields: [] },
        { category: "Оформление", title: "Новый год", icon: "M12 3l5 7h-3l5 7H5l5-7H7zM12 17v4", page: "NewYear.qml", fields: [] },
        { category: "Оформление", title: "Обои и цвета", icon: "M12 3a9 9 0 1 0 0 18c2 0 2-1.500 1.500-2.500S14 16 15.500 16H18a3 3 0 0 0 3-3c0-6-4-10-9-10zM7.500 11h.01M10 7.500h.01M15 7.500h.01", fields: [
            { group: "Обои", path: "desktop.wallpaper", label: "Обои", type: "wallpaper" },
            { group: "Обои", path: "desktop.logo", label: "Логотип ARVEN на встроенных обоях", type: "bool" },
            { group: "Обои", path: "desktop.background", label: "Цвет фона", type: "color" },
            { group: "Цвета", path: "desktop.matugen", label: "Цвета из обоев (matugen)", type: "bool" }
        ] },
        { category: "Оформление", title: "Значки и шрифт", icon: "M4 5h16v14H4zM4 9h16M7 13h.01M10 13h.01M13 13h.01M16 13h.01", page: "Appearance.qml", fields: [] },
        { category: "Оформление", title: "Курсор", icon: "M6 3l13 10h-7l-3 7z", page: "Cursor.qml", fields: [] },
        { category: "Оформление", title: "Окна", icon: "M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5", fields: [
            { group: "Форма", path: "windows.rounded", label: "Скруглённые углы окон", type: "bool" },
            { group: "Форма", path: "windows.corner_radius", label: "Радиус скругления", type: "int", from: 0, to: 20 },
            { group: "Форма", path: "windows.shadow", label: "Тень окон (вместе со скруглением)", type: "bool" },
            { group: "Форма", path: "windows.border_size", label: "Толщина рамки", type: "int", from: 0, to: 12 },
            { group: "Заголовок", path: "windows.title_height", label: "Высота заголовка", type: "int", from: 16, to: 60 },
            { group: "Заголовок", path: "windows.font", label: "Шрифт заголовка" },
            { group: "Заголовок", path: "windows.button_style", label: "Вид кнопок (вместе со скруглением)", type: "choice", options: ["pills", "dots", "rings"] },
            { group: "Заголовок", path: "windows.buttons", label: "Кнопки окна", type: "buttons" },
            { group: "Заголовок", path: "windows.active_color", label: "Цвет активного окна", type: "color" },
            { group: "Заголовок", path: "windows.inactive_color", label: "Цвет неактивного окна", type: "color" }
        ] },
        { category: "Рабочий стол", title: "Панель", icon: "M3 5h18v14H3zM3 15h18M7 17h.01", fields: [
            { group: "Расположение", path: "panel.mode", label: "Вид", type: "choice", options: ["solid", "float", "islands", "dock"] },
            { group: "Расположение", path: "panel.position", label: "Положение", type: "choice", options: ["bottom", "top"] },
            { group: "Расположение", path: "panel.height", label: "Высота", type: "int", from: 32, to: 64, step: 2 },
            { group: "Прозрачность", path: "panel.opacity", label: "Непрозрачность, %", type: "slider", from: 30, to: 100 },
            { group: "Прозрачность", path: "panel.blur", label: "Размытие под панелью (только заполненная)", type: "bool" },
            { group: "Состав", path: "panel", label: "Виджеты", type: "panel" }
        ] },
        { category: "Рабочий стол", title: "Пуск", icon: "M5 5h5v5H5zM14 5h5v5h-5zM5 14h5v5H5zM14 14h5v5h-5z", fields: [
            { group: "Виджеты", path: "launcher.tiles", label: "Плитки", type: "tiles" },
            { group: "Виджеты", path: "launcher.media", label: "Плитка «что играет» с cava", type: "bool" },
            { group: "Виджеты", path: "launcher.city", label: "Город для погоды" },
            { group: "Прочее", path: "launcher.face", label: "Аватар (пусто = ~/.face.icon)" },
            { group: "Прочее", path: "launcher.hidden", label: "Скрытые программы, по имени .desktop-файла на строку", type: "lines" }
        ] },
        { category: "Рабочий стол", title: "Столы и анимации", icon: "M4 7h10M18 7h2M4 17h2M10 17h10M16 5v4M8 15v4", fields: [
            { group: "Рабочие столы", path: "desktop.workspaces", label: "Рабочие столы", type: "int", from: 1, to: 9 },
            { group: "Рабочие столы", path: "desktop.hide_empty", label: "Не показывать пустые столы в индикаторе", type: "bool" },
            { group: "Рабочие столы", path: "desktop.switcher", label: "Индикатор столов вместо анимации переезда", type: "bool" },
            { group: "Рабочие столы", path: "desktop.switch_ms", label: "Сколько виден индикатор столов, мс", type: "int", from: 150, to: 1500, step: 50 },
            { group: "Анимации", path: "animations.enabled", label: "Анимации", type: "bool" },
            { group: "Анимации", path: "animations.duration_ms", label: "Длительность, мс", type: "int", from: 0, to: 1000, step: 10 }
        ] },
        { category: "Рабочий стол", title: "Экран блокировки", icon: "M6 11h12v10H6zM9 11V7a3 3 0 0 1 6 0v4", fields: [
            { group: "Фон", path: "lock.blur", label: "Размытие обоев, %", type: "slider", from: 0, to: 100 },
            { group: "Фон", path: "lock.dim", label: "Затемнение, %", type: "slider", from: 0, to: 90 },
            { group: "Что показывать", path: "lock.intro", label: "Водопад перед блокировкой", type: "bool" },
            { group: "Что показывать", path: "lock.shapes", label: "Фигуры в углах", type: "bool" },
            { group: "Что показывать", path: "lock.media", label: "Что сейчас играет", type: "bool" },
            { group: "Что показывать", path: "lock.battery", label: "Заряд батареи", type: "bool" },
            { group: "Когда блокировать", path: "power.lock_min", label: "Блокировать через, мин (0 = никогда)", type: "int", from: 0, to: 240 },
            { group: "Когда блокировать", path: "power.lock_before_sleep", label: "Блокировать перед сном", type: "bool" },
            { group: "Проверка", path: "lock", label: "Посмотреть, ничего не блокируя", type: "preview" }
        ] },
        { category: "Устройства", title: "Экраны", icon: "M3 4h18v12H3zM8 20h8M12 16v4", page: "Displays.qml", fields: [] },
        { category: "Устройства", title: "Звук", icon: "M4 9h4l5-4v14l-5-4H4zM16 9q3 3 0 6M18.500 6.500q5 5.500 0 11", page: "Sound.qml", fields: [] },
        { category: "Устройства", title: "Wi-Fi", icon: "M3 9q9-8 18 0M6 13q6-5 12 0M9.500 16.500q2.500-2 5 0M12 20h.01", page: "Wifi.qml", fields: [] },
        { category: "Устройства", title: "Bluetooth", icon: "M7 7l10 10-5 4V3l5 4L7 17", page: "Bluetooth.qml", fields: [] },
        { category: "Устройства", title: "Клавиатура и мышь", icon: "M3 6h18v12H3zM7 10h.01M11 10h.01M15 10h.01M8 14h8", fields: [
            { group: "Раскладка", path: "keyboard.layouts", label: "Раскладки", type: "layouts" },
            { group: "Раскладка", path: "keyboard.switch", label: "Переключение раскладок", type: "switch" },
            { group: "Мышь и тачпад", path: "mouse.accel_profile", label: "Ускорение мыши", type: "choice", options: ["flat", "adaptive"] },
            { group: "Мышь и тачпад", path: "mouse.natural_scroll_touchpad", label: "Естественная прокрутка тачпада", type: "bool" },
            { group: "Жесты тачпада", path: "touchpad.gestures", label: "Свайпы тачпада для переключения столов", type: "bool" },
            { group: "Жесты тачпада", path: "touchpad.fingers", label: "Пальцев для свайпа (3 или 4)", type: "int", from: 3, to: 4 }
        ] },
        { category: "Устройства", title: "Горячие клавиши", icon: "M4 6h16v12H4zM7 10h1M11 10h1M15 10h1M7 14h10", fields: [
            { group: "Запуск и окна", path: "keys.terminal", label: "Терминал", type: "key" },
            { group: "Запуск и окна", path: "keys.launcher", label: "Лаунчер", type: "key" },
            { group: "Запуск и окна", path: "keys.files", label: "Файлы", type: "key" },
            { group: "Запуск и окна", path: "keys.browser", label: "Браузер", type: "key" },
            { group: "Запуск и окна", path: "keys.settings", label: "Настройки", type: "key" },
            { group: "Запуск и окна", path: "keys.update", label: "Обновления и магазин", type: "key" },
            { group: "Система", path: "keys.reload", label: "Перезагрузка рабочего стола", type: "key" },
            { group: "Система", path: "keys.lock", label: "Блокировка", type: "key" },
            { group: "Система", path: "keys.screenshot", label: "Снимок области", type: "key" },
            { group: "Система", path: "keys.screenshot_full", label: "Снимок экрана", type: "key" },
            { group: "Система", path: "keys.ocr", label: "Распознать текст со скриншота", type: "key" },
            { group: "Система", path: "keys.clipboard", label: "История буфера", type: "key" },
            { group: "Система", path: "keys.overview", label: "Обзор столов (держать)", type: "key" },
            { group: "Система", path: "keys.server", label: "Серверный режим", type: "key" },
            { group: "Система", path: "keys.close", label: "Закрыть окно", type: "key" },
            { group: "Система", path: "keys.fullscreen", label: "Во весь экран", type: "key" },
            { group: "Система", path: "keys.minimize", label: "Свернуть", type: "key" },
            { group: "Звук и яркость", path: "keys.vol_up", label: "Громкость больше", type: "key" },
            { group: "Звук и яркость", path: "keys.vol_down", label: "Громкость меньше", type: "key" },
            { group: "Звук и яркость", path: "keys.mute", label: "Выключить звук", type: "key" },
            { group: "Звук и яркость", path: "keys.mic", label: "Микрофон", type: "key" },
            { group: "Звук и яркость", path: "keys.light_up", label: "Яркость больше", type: "key" },
            { group: "Звук и яркость", path: "keys.light_down", label: "Яркость меньше", type: "key" },
            { group: "Звук и яркость", path: "keys.play", label: "Пауза или играть", type: "key" },
            { group: "Столы и сетка", path: "keys.grid_left", label: "Окно в левую половину", type: "key" },
            { group: "Столы и сетка", path: "keys.grid_right", label: "Окно в правую половину", type: "key" },
            { group: "Столы и сетка", path: "keys.grid_up", label: "Окно в центр", type: "key" },
            { group: "Столы и сетка", path: "keys.grid_down", label: "Вернуть окно из сетки", type: "key" },
            { group: "Пресеты окон", path: "keys.grid_top", label: "Окно в верхнюю половину", type: "key" },
            { group: "Пресеты окон", path: "keys.grid_bottom", label: "Окно в нижнюю половину", type: "key" },
            { group: "Пресеты окон", path: "keys.grid_tl", label: "Окно в левый верхний угол", type: "key" },
            { group: "Пресеты окон", path: "keys.grid_tr", label: "Окно в правый верхний угол", type: "key" },
            { group: "Пресеты окон", path: "keys.grid_bl", label: "Окно в левый нижний угол", type: "key" },
            { group: "Пресеты окон", path: "keys.grid_br", label: "Окно в правый нижний угол", type: "key" }
        ] },
        { category: "Система", title: "Питание", icon: "M12 3v8M7 6a8 8 0 1 0 10 0", fields: [
            { group: "Режим", path: "power", label: "Режим", type: "profile" },
            { group: "Простой", path: "power.screen_off_min", label: "Гасить экран через, мин (0 = никогда)", type: "int", from: 0, to: 240 },
            { group: "Простой", path: "power.sleep_min", label: "Усыплять через, мин (0 = никогда)", type: "int", from: 0, to: 480, step: 5 }
        ] },
        { category: "Система", title: "Приложения по умолчанию", icon: "M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5", fields: [
            { group: "По умолчанию", path: "apps.terminal", label: "Терминал" },
            { group: "По умолчанию", path: "apps.browser", label: "Браузер" },
            { group: "По умолчанию", path: "apps.files", label: "Файловый менеджер (пусто = системный)" },
            { group: "По умолчанию", path: "apps.lock", label: "Блокировка" },
            { group: "По умолчанию", path: "apps.settings", label: "Настройки (пусто = Arven Settings)" }
        ] },
        { category: "Система", title: "Автозапуск", icon: "M5 4h14v16H5zM9 8l6 4-6 4z", page: "Autostart.qml", fields: [] },
        { category: "Система", title: "Принтеры", icon: "M6 9V3h12v6M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2M6 14h12v7H6z", page: "Printers.qml", fields: [] }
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

    function load(ignoreUser) {
        try {
            const base = JSON.parse(defaultsFile.text())
            const user = ignoreUser ? "" : userFile.text()
            values = user ? merge(base, JSON.parse(user)) : base
            loaded = true
        } catch (error) {
            status = "Не удалось прочитать настройки: " + error
        }
    }

    property var applyThen: null
    function apply(then) {
        status = "Применяю…"
        applyThen = typeof then === "function" ? then : null
        saver.command = [root + "/bin/arven-apply", "--save", JSON.stringify(values)]
        saver.running = true
    }
    // после импорта настроек перечитываем файл и обновляем страницы
    // reload() не ждёт загрузки, поэтому значения берём в onLoaded
    property bool reloadPending: false
    function reloadSettings() {
        reloadPending = true
        userFile.reload()
    }

    FileView { id: defaultsFile; path: app.root + "/defaults/settings.json"; blockLoading: true }
    FileView {
        id: userFile
        path: app.configDir + "/settings.json"
        blockLoading: true
        printErrors: false
        onLoaded: if (app.reloadPending) {
            app.reloadPending = false
            app.load()
        }
        onLoadFailed: if (app.reloadPending) {
            app.reloadPending = false
            app.load(true)
        }
    }

    Process {
        id: saver
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            const done = app.applyThen
            app.applyThen = null
            app.status = exitCode === 0 ? "Сохранено" : errors.text.trim()
            if (exitCode === 0 && done) done()
        }
    }

    Component.onCompleted: {
        load()
        // ARVEN_PAGE="Экраны" открывает сразу нужный раздел (меню рабочего стола)
        const wanted = pages.findIndex(item => item.title === Quickshell.env("ARVEN_PAGE"))
        if (wanted >= 0) page = wanted
    }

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
                Layout.preferredWidth: 220
                color: Style.side

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 12
                    anchors.rightMargin: 2
                    contentHeight: menu.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ArScrollBar {}

                    Column {
                        id: menu
                        width: parent.width - 10      // справа место под ползунок
                        spacing: 4
                        ArField {
                            id: search
                            width: parent.width
                            implicitHeight: 44
                            leftPadding: 16
                            placeholderText: "Поиск настроек"
                            text: app.query
                            onTextEdited: app.query = text
                            onAccepted: app.open(app.results[0])
                            Keys.onEscapePressed: app.query = ""
                            background: Rectangle {
                                radius: height / 2
                                color: Style.card
                                border.width: search.activeFocus ? 2 : 0
                                border.color: Style.accent
                            }
                            Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }
                        }
                        Text {
                            visible: app.query.trim() !== "" && app.results.length === 0
                            text: "Ничего не нашлось"
                            color: Style.muted
                            font.pixelSize: 13
                            padding: 12
                        }
                        Repeater {
                            model: app.results
                            Rectangle {
                                id: hit
                                required property var modelData
                                width: menu.width
                                height: lines.implicitHeight + 16
                                radius: 16
                                color: hitArea.containsMouse ? Style.card : "transparent"
                                Column {
                                    id: lines
                                    anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
                                    Text { width: parent.width; text: hit.modelData.title; color: Style.text; font.pixelSize: 13; wrapMode: Text.Wrap }
                                    Text { width: parent.width; text: hit.modelData.where; color: Style.muted; font.pixelSize: 11 }
                                }
                                MouseArea { id: hitArea; anchors.fill: parent; hoverEnabled: true; onClicked: app.open(hit.modelData) }
                            }
                        }
                        Repeater {
                            model: app.pages
                            Column {
                                id: entry
                                visible: app.query.trim() === ""
                                required property var modelData
                                required property int index
                                width: menu.width
                                Text {
                                    visible: entry.index === 0 || app.pages[entry.index - 1].category !== entry.modelData.category
                                    text: entry.modelData.category
                                    color: Style.muted
                                    font.pixelSize: 11
                                    leftPadding: 12
                                    topPadding: 10
                                    bottomPadding: 4
                                }
                        Rectangle {
                            id: nav
                            readonly property var modelData: entry.modelData
                            readonly property int index: entry.index
                            readonly property bool current: app.page === index
                            width: parent.width
                            height: 44
                            radius: current ? 24 : 16
                            color: current ? Style.accent : navArea.containsMouse ? Style.card : "transparent"
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Rectangle {
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32
                                height: 32
                                radius: nav.current ? 10 : 16
                                color: nav.current ? Style.onAccent : Style.soft
                                Behavior on radius { NumberAnimation { duration: 200 } }
                                Shape {
                                    anchors.centerIn: parent
                                    width: 24
                                    height: 24
                                    scale: 0.8
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeColor: nav.current ? Style.accent : Style.text
                                        strokeWidth: 2
                                        fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        PathSvg { path: nav.modelData.icon }
                                    }
                                }
                            }
                            Text {
                                x: 52
                                anchors.verticalCenter: parent.verticalCenter
                                text: nav.modelData.title
                                color: nav.current ? Style.onAccent : Style.text
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            MouseArea {
                                id: navArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !app.locked
                                onClicked: app.page = nav.index
                            }
                        }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 20
                spacing: 14

                RowLayout {
                    spacing: 16
                    Text {
                        text: app.pages[app.page].title
                        color: Style.text
                        font.pixelSize: 36
                        font.weight: Font.Bold
                    }
                    // тема программ, действует после повторного входа
                    ArTheme {
                        visible: app.loaded && app.pages[app.page].title === "Обои и цвета"
                        dark: app.loaded ? app.read("desktop.dark") : true
                        onEdited: next => app.write("desktop.dark", next)
                    }
                }

                ArScrollView {
                    id: scroll
                    visible: !app.pages[app.page].page
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.rightMargin: -gutter

                    ColumnLayout {
                        width: scroll.availableWidth
                        spacing: 2
                        Repeater {
                            model: app.loaded ? app.pages[app.page].fields : []
                            ColumnLayout {
                                id: block
                                required property var modelData
                                required property int index
                                readonly property var fields: app.pages[app.page].fields
                                readonly property bool first: index === 0 || fields[index - 1].group !== modelData.group
                                readonly property bool last: index === fields.length - 1 || fields[index + 1].group !== modelData.group
                                Layout.fillWidth: true
                                spacing: 0
                                // ждём, пока страница разложится, потом прокручиваем
                                Timer {
                                    interval: 120
                                    running: app.find !== "" && app.find === block.modelData.path
                                    onTriggered: {
                                        const view = scroll.contentItem
                                        view.contentY = Math.max(0, Math.min(block.y, view.contentHeight - view.height))
                                        flash.restart()
                                        app.find = ""
                                    }
                                }
                                SequentialAnimation {
                                    id: flash
                                    loops: 2
                                    NumberAnimation { target: block; property: "opacity"; to: 0.35; duration: 180 }
                                    NumberAnimation { target: block; property: "opacity"; to: 1; duration: 260 }
                                }
                                Text {
                                    visible: block.first
                                    text: block.modelData.group || ""
                                    color: Style.accent
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    Layout.leftMargin: 16
                                    Layout.topMargin: block.index ? 16 : 0
                                    Layout.bottomMargin: 8
                                }
                            Rectangle {
                                id: row
                                readonly property var modelData: block.modelData
                                readonly property bool first: block.first
                                readonly property bool last: block.last
                                readonly property bool tall: ["wallpaper", "lines", "tiles", "panel", "buttons", "layouts", "profile", "slider"].indexOf(modelData.type) >= 0
                                Layout.fillWidth: true
                                implicitHeight: content.implicitHeight + 32
                                radius: 6
                                topLeftRadius: first ? 28 : 6
                                topRightRadius: first ? 28 : 6
                                bottomLeftRadius: last ? 28 : 6
                                bottomRightRadius: last ? 28 : 6
                                color: Style.card

                                GridLayout {
                                    id: content
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 24
                                    anchors.rightMargin: 20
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
                                        sourceComponent: ({ int: intField, bool: boolField, lines: linesField, wallpaper: wallpaperField, color: colorField, choice: choiceField, tiles: tilesField, panel: panelField, buttons: buttonsField, layouts: layoutsField, switch: switchField, key: keyField, profile: profileField, slider: sliderField, preview: previewField })[field.type] || textField
                                    }
                                }
                            }
                            }
                        }
                    }
                }

                // страницы, которые сами всё применяют
                Loader {
                    id: custom
                    active: !!app.pages[app.page].page
                    visible: active
                    source: active ? "pages/" + app.pages[app.page].page : ""
                    onLoaded: if (item.hasOwnProperty("app")) item.app = app
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    // ползунок прокручиваемых страниц уходит в поле окна
                    Layout.rightMargin: item && item.gutter ? -item.gutter : 0
                }

                Text {
                    visible: custom.active && custom.status === Loader.Error
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Style.text
                    text: "Страница не загрузилась. Ошибка в терминале, из которого запущены настройки."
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
        id: previewField
        RowLayout {
            Item { Layout.fillWidth: true }
            ArButton {
                text: "Применить и открыть пробу"
                primary: true
                onClicked: { app.apply(); open.restart() }
            }
            // даём настройкам записаться, потом открываем
            Timer {
                id: open
                interval: 1200
                onTriggered: Quickshell.execDetached([app.root + "/bin/arven-lock", "--preview"])
            }
        }
    }
    Component {
        id: sliderField
        RowLayout {
            spacing: 12
            ArSlider {
                id: drag
                property int current: app.read(field.path) ?? field.to
                Layout.fillWidth: true
                value: (current - field.from) / (field.to - field.from)
                onMoved: next => {
                    current = Math.round(field.from + next * (field.to - field.from))
                    app.write(field.path, current)
                }
            }
            Text { text: drag.current + "%"; color: Style.text; font.pixelSize: 14; Layout.preferredWidth: 44 }
        }
    }
    Component {
        id: profileField
        ArProfiles {}
    }
    Component {
        id: tilesField
        ArTiles {
            Component.onCompleted: tiles = app.read(field.path)
            onEdited: next => app.write(field.path, next)
        }
    }
    Component {
        id: panelField
        ArChips {
            readonly property var sides: ["left", "center", "right"]
            titles: ["Слева", "По центру", "Справа"]
            names: ({ launcher: "Пуск", dock: "Док", windows: "Окна", workspaces: "Столы", clock: "Часы",
                tray: "Трей", layout: "Раскладка", volume: "Громкость", wifi: "Wi-Fi", bluetooth: "Bluetooth", battery: "Батарея",
                settings: "Настройки", power: "Питание", media: "Плеер", usage: "Загрузка" })
            lists: sides.map(side => app.read("panel." + side).split(" ").filter(id => id))
            onEdited: next => sides.forEach((side, i) => app.write("panel." + side, next[i].join(" ")))
        }
    }
    Component {
        id: buttonsField
        ArChips {
            titles: ["В заголовке окна"]
            names: ({ minimize: "Свернуть", maximize: "Развернуть", close: "Закрыть" })
            lists: [app.read(field.path).split(" ").filter(id => id)]
            onEdited: next => app.write(field.path, next[0].join(" "))
        }
    }
    Component {
        id: layoutsField
        ArLayouts {
            value: app.read(field.path)
            onEdited: next => app.write(field.path, next)
        }
    }
    Component {
        id: switchField
        ArSelect {
            readonly property var codes: ["grp:alt_shift_toggle", "grp:win_space_toggle", "grp:caps_toggle", "grp:ctrl_shift_toggle"]
            model: ["Alt + Shift", "Super + Пробел", "Caps Lock", "Ctrl + Shift"]
            currentIndex: codes.indexOf(app.read(field.path))
            onActivated: index => app.write(field.path, codes[index])
        }
    }
    Component {
        id: keyField
        Row {
            spacing: 4
            ArKey {
                id: capture
                value: app.read(field.path)
                onEdited: next => app.write(field.path, next)
            }
            ArButton {
                text: "×"
                onClicked: { capture.value = "none"; app.write(field.path, "none") }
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
                    text: ({ solid: "заполненная", center: "по центру", islands: "островами", dock: "док", float: "плавающая", bottom: "снизу", top: "сверху",
                        flat: "без ускорения", adaptive: "с ускорением",
                        pills: "капсулы", dots: "точки", rings: "кружки" })[modelData] || modelData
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

            readonly property string home: Quickshell.env("HOME")
            property string folder: app.read("desktop.wallpaper_dir") || "~/Pictures/Wallpapers"
            FolderListModel {
                id: own
                folder: "file://" + picker.folder.replace(/^~/, picker.home)
                nameFilters: ["*.png", "*.jpg", "*.jpeg"]
                showDirs: false
            }
            function all() {
                const list = ["dusk.png", "hills.png", "paper.png"]
                for (let i = 0; i < own.count; i++)
                    list.push(own.get(i, "filePath"))
                return list
            }

            ArWallpapers {
                Layout.fillWidth: true
                model: own.count >= 0 ? picker.all() : []
                current: picker.current
                builtin: app.root + "/wallpapers/"
                onChosen: name => picker.choose(name)
            }
            ArField {
                Layout.fillWidth: true
                placeholderText: "Папка со своими обоями"
                text: picker.folder
                onEditingFinished: {
                    picker.folder = text
                    app.write("desktop.wallpaper_dir", text)
                }
            }
        }
    }
}
