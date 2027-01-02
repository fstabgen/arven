import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../js/Sound.js" as Sound

// Приветствие при первом входе: ноутбук, три карточки, чек-лист и выход в рабочий стол.
// Запускается через bin/arven-welcome, Esc пропускает.
ShellRoot {
    id: app
    readonly property string root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")

    function finish() {
        // метка: в следующий раз не показывать
        const mark = Quickshell.env("ARVEN_MARK")
        if (mark) Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && : >"$1"', "sh", mark])
        Qt.quit()
    }

    PanelWindow {
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "transparent"      // в конце сцена тает, и под ней рабочий стол

        Rectangle {
            id: scene
            anchors.fill: parent
            color: "black"
            focus: true

            // ── тексты карточек: строка — абзац, пара — клавиши и что они делают ──
            readonly property var cards: [
                { title: "Добро пожаловать в Arven!", body: [] },
                { title: "Горячие клавиши", body: [
                    ["Super + D", "пуск"], ["Super + Q", "терминал"], ["Super + F", "браузер"],
                    ["Super + C", "закрыть окно"], ["Super + E", "файлы"],
                    ["Super + V", "буфер обмена"], ["Super + I", "настройки"], ["Super + L", "блокировка"],
                    ["Super + U", "обновления и магазин"] ] },
                { title: "Снимки и обновления", body: [
                    "Arven Update обновляет рабочий стол одной кнопкой. Остальную систему он не трогает.",
                    "Снимок запоминает, какой была система. Если что-то сломалось, выбери снимок и удерживай «откатить».",
                    "Вкладка «Снимки» есть, если при установке включён откат." ] }
            ]

            property int active: -1      // карточка справа
            property int aside: -1       // карточка слева
            property int pending: 0
            property bool done: false    // карточки кончились
            property bool canLeave: false
            property real zoom: 1

            // ── чек-лист после карточек ──
            property bool checklist: false
            property bool netDone: false
            property string netText: "проверяю подключение…"
            property bool soundDone: false
            property string soundText: ""
            property bool wallDone: false
            property string wallText: ""
            property bool updateDone: false
            property string updateText: ""

            function checkNet() {
                if (netCheck.running) return
                netText = "проверяю…"
                netCheck.running = true
            }
            function checkSound() {
                if (soundInfo.running) return
                soundText = "смотрю громкость…"
                soundInfo.running = true
            }
            function playSound() {
                if (soundPlay.running) return
                soundText = "играет сигнал…"
                soundPlay.running = true
            }
            function openWallpapers() {
                Quickshell.execDetached(["env", "ARVEN_PAGE=Обои и цвета", "quickshell", "-p", app.root + "/settings-ui"])
                wallDone = true
                wallText = "настройки открыты в соседнем окне"
            }
            function openUpdates() {
                Quickshell.execDetached(["quickshell", "-p", app.root + "/update-ui"])
                updateDone = true
                updateText = "окно обновлений открыто"
            }
            onChecklistChanged: if (checklist) { checkNet(); checkSound() }

            // интернет: состояние NetworkManager и проверка связи
            Process {
                id: netCheck
                command: ["sh", "-c", "nmcli -t -f STATE general 2>/dev/null; nmcli networking connectivity check 2>/dev/null"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const lines = text.split("\n").map(line => line.trim()).filter(line => line)
                        const state = lines[0] || "", connectivity = lines[1] || ""
                        if (state === "connected" || connectivity === "full" || connectivity === "limited") {
                            scene.netDone = true
                            scene.netText = connectivity === "limited" ? "подключено, связь ограничена" : "подключено"
                        } else if (state === "connecting") {
                            scene.netDone = false
                            scene.netText = "подключается…"
                        } else {
                            scene.netDone = false
                            scene.netText = state === "" && connectivity === "" ? "не удалось проверить сеть" : "нет подключения"
                        }
                    }
                }
            }
            // звук: громкость выхода
            Process {
                id: soundInfo
                command: ["sh", "-c", "if command -v wpctl >/dev/null 2>&1; then wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null; "
                    + "elif command -v pactl >/dev/null 2>&1; then pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null; fi"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        let percent = -1
                        const first = /Volume:\s*([\d.,]+)/.exec(text)
                        if (first) percent = Math.round(Number(first[1].replace(",", ".")) * 100)
                        else {
                            const second = /(\d+)%/.exec(text)
                            if (second) percent = Number(second[1])
                        }
                        if (percent >= 0) {
                            scene.soundText = "громкость " + percent + "%"
                            scene.soundDone = true
                        } else {
                            scene.soundText = "выход не найден"
                            scene.soundDone = false
                        }
                    }
                }
            }
            // звук: короткий сигнал для проверки
            Process {
                id: soundPlay
                command: ["sh", "-c", Sound.command(70)]
                onExited: exitCode => {
                    if (exitCode === 0) {
                        scene.soundDone = true
                        scene.soundText = "сигнал проигран"
                    } else {
                        scene.soundText = "не удалось воспроизвести"
                    }
                }
            }

            Component.onCompleted: { forceActiveFocus(); intro.start() }

            Keys.onEscapePressed: finish()      // пропустить приветствие
            Keys.onPressed: event => {
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Right, Qt.Key_Space].indexOf(event.key) < 0) return
                event.accepted = true
                if (canLeave) leave.start()
                else if (active >= 0 && deck.itemAt(active).ready) next()
            }

            function next() {
                const i = active
                if (i === 0) hide.start()                // ноутбук уезжает вниз
                aside = i
                active = -1
                if (i < cards.length - 1) {
                    pending = i + 1
                    enter.interval = i === 0 ? 600 : 350
                    enter.start()
                } else {
                    done = true
                    finale.start()
                }
            }

            Timer { id: enter; onTriggered: scene.active = scene.pending }

            // ── буква за буквой: сначала случайный знак, потом настоящий ──
            component Typed: Flow {
                id: typed
                property string text
                property real clock: 0       // сколько миллисекунд идёт карточка
                property real delay: 0
                property int step: 14
                property int px: 18
                property int weight: Font.Normal
                property color ink: "#a6a6a6"
                readonly property string noise: "АБВГДЖЗИКЛМНПРСТУФХЦЧШЭЮЯ#$%&*+=<>?0123456789"
                readonly property var words: {
                    let n = 0
                    return text.split(" ").filter(w => w).map(w => {
                        const item = { word: w, first: n }
                        n += w.length
                        return item
                    })
                }
                FontMetrics { id: metrics; font.pixelSize: typed.px; font.weight: typed.weight }
                readonly property real natural: metrics.advanceWidth(text) + 6   // ширина в одну строку
                spacing: metrics.advanceWidth(" ")

                Repeater {
                    model: typed.words
                    Row {
                        id: word
                        required property var modelData
                        Repeater {
                            model: word.modelData.word.length
                            Item {
                                required property int index
                                readonly property string letter: word.modelData.word.charAt(index)
                                readonly property real since: typed.clock - typed.delay - (word.modelData.first + index) * typed.step
                                width: ghost.implicitWidth        // место держит настоящая буква
                                height: ghost.implicitHeight
                                Text { id: ghost; visible: false; text: parent.letter; font.pixelSize: typed.px; font.weight: typed.weight }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: parent.since >= 180 && parent.since < 420 ? -5 * (1 - (parent.since - 180) / 240) : 0
                                    text: parent.since < 0 ? ""
                                        : parent.since < 180 ? typed.noise.charAt(Math.floor(Math.random() * typed.noise.length))
                                        : parent.letter
                                    opacity: parent.since < 180 ? 0.5 : 1
                                    color: typed.ink
                                    font.pixelSize: typed.px
                                    font.weight: typed.weight
                                }
                            }
                        }
                    }
                }
            }

            component Card: Rectangle {
                id: card
                property var info
                property int number: 0
                property int total: 3
                property bool current: false
                property real clock: 0
                property bool typing: false
                signal pressed()

                readonly property var plan: {
                    const count = s => s.split(" ").join("").length
                    let t = count(info.title) * 45 + 200
                    const rows = info.body.map(line => {
                        const bind = Array.isArray(line)
                        const row = { bind: bind, keys: bind ? line[0] : "", text: bind ? line[1] : line, delay: t }
                        t += bind ? (count(line[0]) + count(line[1])) * 16 + 60 : count(line) * 14 + 100
                        return row
                    })
                    return { rows: rows, end: t }
                }
                readonly property bool ready: clock >= plan.end

                width: 520
                height: 480
                radius: 26
                color: "black"
                border.width: 2
                border.color: "white"

                onCurrentChanged: if (current) begin.restart()
                Timer { id: begin; interval: 750; onTriggered: card.typing = true }
                Timer { interval: 30; repeat: true; running: card.typing && card.clock < card.plan.end + 500; onTriggered: card.clock += 30 }

                Typed {
                    id: heading
                    x: 44; y: 44; width: 432
                    text: card.info.title
                    clock: card.clock
                    step: 45
                    px: 32
                    weight: Font.DemiBold
                    ink: "white"
                }

                Column {
                    x: 44
                    anchors { top: heading.bottom; topMargin: 20 }
                    Repeater {
                        model: card.plan.rows
                        Item {
                            id: row
                            required property var modelData
                            visible: card.clock >= modelData.delay
                            width: 432
                            height: modelData.bind ? 31 : paragraph.implicitHeight + 14

                            Rectangle {
                                visible: row.modelData.bind
                                width: 128; height: 27; radius: 8
                                color: "black"
                                border.width: 1
                                border.color: "white"
                                Typed {
                                    anchors.centerIn: parent
                                    width: natural
                                    text: row.modelData.keys
                                    clock: card.clock
                                    delay: row.modelData.delay
                                    step: 16
                                    px: 15
                                    ink: "white"
                                }
                            }
                            Typed {
                                visible: row.modelData.bind
                                x: 144; y: 3; width: 280
                                text: row.modelData.bind ? row.modelData.text : ""
                                clock: card.clock
                                delay: row.modelData.delay + row.modelData.keys.split(" ").join("").length * 16
                                step: 16
                                px: 16
                            }
                            Typed {
                                id: paragraph
                                visible: !row.modelData.bind
                                width: 432
                                text: row.modelData.bind ? "" : row.modelData.text
                                clock: card.clock
                                delay: row.modelData.delay
                            }
                        }
                    }
                }

                Row {
                    x: 44
                    y: 414
                    spacing: 8
                    Repeater {
                        model: card.total
                        Rectangle {
                            required property int index
                            width: index === card.number ? 22 : 8
                            height: 8
                            radius: 4
                            color: index === card.number ? "white" : "black"
                            border.width: 1
                            border.color: "white"
                        }
                    }
                }

                Rectangle {
                    x: 366; y: 396; width: 110; height: 44; radius: 22
                    color: hover.containsMouse ? "white" : "black"
                    border.width: 2
                    border.color: "white"
                    scale: hover.pressed ? 0.96 : 1
                    opacity: card.ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 400 } }
                    Text {
                        anchors.centerIn: parent
                        text: "далее"
                        color: hover.containsMouse ? "black" : "white"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        enabled: card.ready && card.current
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.pressed()
                    }
                }
            }

            // ── всё рисуется на поле 1280x720 и растягивается под экран ──
            Item {
                width: 1280
                height: 720
                anchors.centerIn: parent
                scale: Math.min(scene.width / 1280, scene.height / 720)

                Item {
                    anchors.fill: parent
                    transform: Scale { origin.x: 640; origin.y: 320; xScale: scene.zoom; yScale: scene.zoom }

                    // ── ноутбук и стол; точка (0, 0) — петля крышки ──
                    Item {
                        id: device
                        property real size: 1.1
                        property real turn: 0
                        property real lid: 0         // 0 закрыт, 1 открыт
                        readonly property real angle: (1 - lid) * 88 * Math.PI / 180
                        readonly property real near: 3000 / (3000 - 330 * Math.sin(angle))
                        readonly property real peak: -330 * Math.cos(angle) * near
                        readonly property real half: 260 * near
                        readonly property real corner: 14 * -peak / 330
                        x: 640
                        y: 570
                        opacity: 0
                        transform: [
                            Scale { xScale: device.size; yScale: device.size },
                            Rotation { axis { x: 0; y: 1; z: 0 } angle: device.turn }
                        ]

                        Shape {
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: "white"; strokeWidth: 2; fillColor: "transparent"
                                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                PathSvg {
                                    path: "M-258 0H258L300 28H-300Z M-214 7H214L226 19H-226Z "
                                        + "M-300 28V32Q-300 40 -290 40H290Q300 40 300 32V28 "
                                        + "M-376 40H376Q380 40 380 44V50Q380 54 376 54H-376Q-380 54 -380 50V44Q-380 40 -376 40Z "
                                        + "M-320 54V200 M320 54V200"
                                }
                            }
                        }

                        Shape {                  // крышка: трапеция, чем ближе к закрытой, тем ниже и шире
                            visible: device.lid > 0.01
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: "white"; strokeWidth: 2; fillColor: "black"
                                joinStyle: ShapePath.RoundJoin
                                PathSvg {
                                    path: {
                                        const h = device.half, t = device.peak, c = device.corner
                                        return "M-260 0L" + -h + " " + (t + c)
                                            + "Q" + -h + " " + t + " " + (-h + 14) + " " + t
                                            + "L" + (h - 14) + " " + t
                                            + "Q" + h + " " + t + " " + h + " " + (t + c) + "L260 0Z"
                                    }
                                }
                            }
                        }

                        Item {                   // экран
                            id: lcd
                            x: -250; y: -320; width: 500; height: 310
                            clip: true
                            visible: device.lid > 0.15
                            transform: Scale { origin.x: 250; origin.y: 320; yScale: -device.peak / 330 }

                            property real wipe: 0
                            Column {             // логи systemd
                                x: 10 - 520 * lcd.wipe
                                anchors { bottom: parent.bottom; bottomMargin: 8 }
                                opacity: 1 - lcd.wipe
                                Repeater {
                                    model: ListModel { id: journal }
                                    Text {
                                        required property string line
                                        height: 14
                                        text: line
                                        textFormat: Text.StyledText
                                        color: "#8c8c8c"
                                        font.family: "monospace"
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            // логотип: каждая «гора» открывается слева направо
                            Item {
                                id: logo
                                property real tall: 0
                                property real low: 0
                                property real word: 0
                                property bool small: false
                                width: 560; height: 480
                                x: -30
                                y: small ? -119 : -85
                                scale: small ? 0.3214 : 0.4464

                                Item {
                                    visible: logo.tall > 0      // при нулевой ширине clip не режет
                                    width: 560 * logo.tall; height: 480; clip: true
                                    Shape {
                                        preferredRendererType: Shape.CurveRenderer
                                        ShapePath {
                                            strokeColor: "white"; strokeWidth: 5; fillColor: "transparent"
                                            joinStyle: ShapePath.RoundJoin
                                            PathSvg { path: "M280 0L545 229L503 270L280 80L57 270L15 229Z" }
                                        }
                                    }
                                }
                                Item {
                                    visible: logo.low > 0
                                    width: 560 * logo.low; height: 480; clip: true
                                    Shape {
                                        preferredRendererType: Shape.CurveRenderer
                                        ShapePath {
                                            strokeColor: "white"; strokeWidth: 5; fillColor: "transparent"
                                            joinStyle: ShapePath.RoundJoin
                                            PathSvg { path: "M280 172L434 312L370 334L280 252L190 334L126 312Z" }
                                        }
                                    }
                                }
                                Shape {
                                    x: 30
                                    y: 388 + 8 * (1 - logo.word)
                                    opacity: logo.word
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeColor: "white"; strokeWidth: 5; fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap
                                        PathSvg {
                                            path: "M0 40a40 40 0 1 1 80 0a40 40 0 1 1-80 0M80 0V80M132 80V0M132 28A28 28 0 0 1 167.2 1"
                                                + "M200 0L236 78L272 0M308 40H388M378.6 65.7A40 40 0 1 1 388 40"
                                                + "M428 80V0M428 36A36 36 0 0 1 500 36M500 36V80"
                                        }
                                    }
                                }
                            }

                            Text {
                                id: press
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 }
                                text: "нажми, чтобы продолжить"
                                color: "white"
                                font.pixelSize: 19
                                opacity: 0
                                SequentialAnimation on opacity {
                                    running: scene.canLeave
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 1; duration: 700 }
                                    NumberAnimation { to: 0.35; duration: 900 }
                                }
                            }
                        }

                        Shape {                  // закрытый ноутбук
                            opacity: 1 - Math.min(1, device.lid * 12)
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: "white"; strokeWidth: 2; fillColor: "black"
                                joinStyle: ShapePath.RoundJoin
                                PathSvg { path: "M-258 -10H258L300 18V28H-300V18Z M-300 18H300" }
                            }
                        }

                        MouseArea {
                            x: -260; y: -330; width: 520; height: 330
                            enabled: scene.canLeave
                            cursorShape: scene.canLeave ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: leave.start()
                        }
                    }

                    Repeater {
                        id: deck
                        model: scene.cards.length
                        Card {
                            required property int index
                            info: scene.cards[index]
                            number: index
                            total: scene.cards.length
                            current: index === scene.active
                            y: 120
                            x: scene.done ? -560
                                : index === scene.active ? 670
                                : index === scene.aside ? 90
                                : index < Math.max(scene.active, scene.aside) ? -560 : 1300
                            opacity: scene.done ? 0 : index === scene.active ? 1 : index === scene.aside ? 0.6 : 0
                            Behavior on x { NumberAnimation { duration: 850; easing.type: Easing.InOutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 500 } }
                            onPressed: scene.next()
                        }
                    }
                }
            }

            // ── логи ──
            property var lines: []
            property int printed: 0

            function boot() {
                const ok = "[\u00a0\u00a0<font color=\"#ffffff\"><b>OK</b></font>\u00a0\u00a0]\u00a0"
                const nb = s => s.split(" ").join("\u00a0")
                const units = ["Journal Service", "udev Kernel Device Manager", "D-Bus System Message Bus",
                    "Network Manager", "Permit User Sessions", "Greeter daemon"]
                const targets = ["Local File Systems", "Basic System", "Network", "Graphical Interface"]
                const out = []
                units.forEach((u, i) => {
                    out.push(nb("         Starting " + u + "..."), ok + nb("Started " + u + "."))
                    if (i % 2 && targets[(i - 1) / 2]) out.push(ok + nb("Reached target " + targets[(i - 1) / 2] + "."))
                })
                out.push(ok + nb("Reached target " + targets[targets.length - 1] + "."))
                lines = out
                typist.start()
            }

            Timer {
                id: typist
                interval: 60
                repeat: true
                onTriggered: {
                    journal.append({ line: scene.lines[scene.printed] })
                    if (++scene.printed >= scene.lines.length) stop()
                    else interval = 1200 / scene.lines.length * (0.3 + Math.random() * 1.4)   // неровный темп
                }
            }

            // ── что за чем идёт ──
            SequentialAnimation {
                id: intro
                PauseAnimation { duration: 200 }
                ParallelAnimation {
                    NumberAnimation { target: device; property: "opacity"; to: 1; duration: 500 }
                    NumberAnimation { target: device; property: "y"; to: 500; duration: 600; easing.type: Easing.InOutCubic }
                }
                NumberAnimation { target: device; property: "lid"; to: 1; duration: 800; easing.type: Easing.InOutCubic }
                ScriptAction { script: scene.boot() }
                PauseAnimation { duration: 1500 }
                NumberAnimation { target: lcd; property: "wipe"; to: 1; duration: 350; easing.type: Easing.InCubic }
                NumberAnimation { target: logo; property: "tall"; to: 1; duration: 500; easing.type: Easing.InOutCubic }
                NumberAnimation { target: logo; property: "low"; to: 1; duration: 500; easing.type: Easing.InOutCubic }
                NumberAnimation { target: logo; property: "word"; to: 1; duration: 400 }
                PauseAnimation { duration: 500 }
                NumberAnimation { target: device; property: "lid"; to: 0; duration: 1050; easing.type: Easing.InOutCubic }
                ParallelAnimation {      // в сторону, освобождая место тексту
                    NumberAnimation { target: device; property: "x"; to: 340; duration: 1000; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "y"; to: 470; duration: 1000; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "size"; to: 0.82; duration: 1000; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "turn"; to: 20; duration: 1000; easing.type: Easing.InOutCubic }
                }
                ScriptAction { script: scene.active = 0 }
            }

            NumberAnimation { id: hide; target: device; property: "y"; to: 1150; duration: 1000; easing.type: Easing.InOutCubic }

            SequentialAnimation {
                id: finale
                PauseAnimation { duration: 700 }
                ScriptAction { script: { logo.small = true } }
                ParallelAnimation {
                    NumberAnimation { target: device; property: "x"; to: 330; duration: 900; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "y"; to: 470; duration: 900; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "size"; to: 0.82; duration: 900; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "turn"; to: 0; duration: 900; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: device; property: "lid"; to: 1; duration: 1050; easing.type: Easing.InOutCubic }
                }
                ScriptAction { script: { scene.canLeave = true; scene.checklist = true } }
            }

            // шаг чек-листа: галочка, название, подпись и кнопка действия
            component Step: Item {
                id: step
                property string title
                property string note
                property string action: ""
                property bool done: false
                signal pressed()
                width: 440
                height: 62
                Rectangle {
                    x: 0; y: 13; width: 20; height: 20; radius: 10
                    color: step.done ? "white" : "black"
                    border.width: 2
                    border.color: "white"
                    Text {
                        anchors.centerIn: parent
                        visible: step.done
                        text: "✓"
                        color: "black"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }
                }
                Column {
                    x: 34; y: 5; width: 270; spacing: 1
                    Text { text: step.title; color: "white"; font.pixelSize: 17; font.weight: Font.DemiBold }
                    Text {
                        width: 270
                        text: step.note
                        visible: text !== ""
                        color: "#a6a6a6"
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
                Rectangle {
                    visible: step.action !== ""
                    x: step.width - width; y: 14
                    width: actionLabel.implicitWidth + 28
                    height: 32
                    radius: 16
                    color: actionArea.containsMouse ? "white" : "black"
                    border.width: 1.5
                    border.color: "white"
                    Text {
                        id: actionLabel
                        anchors.centerIn: parent
                        text: step.action
                        color: actionArea.containsMouse ? "black" : "white"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: actionArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: step.pressed()
                    }
                }
            }

            // чек-лист после карточек
            Rectangle {
                id: checklistCard
                visible: scene.checklist
                opacity: scene.checklist ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 600 } }
                x: 670; y: 120; width: 520; height: 480
                radius: 26
                color: "black"
                border.width: 2
                border.color: "white"

                Column {
                    x: 40; y: 32; width: 440; spacing: 0
                    Text {
                        text: "Всё готово к работе"
                        color: "white"
                        font.pixelSize: 28
                        font.weight: Font.DemiBold
                    }
                    Item { width: 1; height: 8 }
                    Text {
                        width: 440
                        text: "проверьте главное — или сразу начинайте"
                        color: "#a6a6a6"
                        font.pixelSize: 14
                    }
                    Item { width: 1; height: 10 }
                    Step {
                        title: "Интернет"
                        note: scene.netText
                        action: "Проверить"
                        done: scene.netDone
                        onPressed: scene.checkNet()
                    }
                    Step {
                        title: "Звук"
                        note: scene.soundText !== "" ? scene.soundText : "колонки или наушники"
                        action: "Проверить звук"
                        done: scene.soundDone
                        onPressed: scene.playSound()
                    }
                    Step {
                        title: "Обои"
                        note: scene.wallText !== "" ? scene.wallText : "выберите фон и цвета"
                        action: "Выбрать"
                        done: scene.wallDone
                        onPressed: scene.openWallpapers()
                    }
                    Step {
                        title: "Обновления"
                        note: scene.updateText !== "" ? scene.updateText : "проверьте обновления Arven"
                        action: "Открыть"
                        done: scene.updateDone
                        onPressed: scene.openUpdates()
                    }
                    Item { width: 1; height: 8 }
                    Rectangle {
                        width: 440
                        height: 46
                        radius: 23
                        color: startArea.containsMouse ? "white" : "black"
                        border.width: 2
                        border.color: "white"
                        scale: startArea.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 100 } }
                        Text {
                            anchors.centerIn: parent
                            text: "начать работу"
                            color: startArea.containsMouse ? "black" : "white"
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: startArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: leave.start()
                        }
                    }
                }
            }

            // приближаемся к экрану, чёрный фон тает, под ним настоящий рабочий стол
            SequentialAnimation {
                id: leave
                ParallelAnimation {
                    NumberAnimation { target: scene; property: "zoom"; to: 3.4; duration: 1000; easing.type: Easing.InCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: 650 }
                        NumberAnimation { target: scene; property: "opacity"; to: 0; duration: 350 }
                    }
                }
                ScriptAction { script: finish() }
            }
        }
    }
}
