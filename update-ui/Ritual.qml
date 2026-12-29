import QtQuick
import "ui"

// Откат и новый снимок на всё окно: цвет взрывается из кнопки, посередине большая кнопка,
// пока идёт работа — она наполняется, потом взрывается. Пароль уходит только в sudo.
Item {
    id: ritual
    property string kind: "create"                 // create | rollback
    property string snapshot: ""                   // к какому откатываемся
    property string stage: ""                      // "" · armed · filling · burst · done
    property string error: ""
    property real level: 0
    property real hold: 0                          // 0..1, сколько уже держат кнопку отката
    property var runner                            // function(argv, password, done(code))
    property var complaint                         // function() → текст ошибки
    signal finished()
    signal rolledBack()
    signal reboot()

    readonly property bool rolling: kind === "rollback"
    readonly property color tint: rolling ? Style.danger : Style.fresh
    visible: stage !== "" || flood.amount > 0.001

    function open(what, from, name) {
        kind = what
        snapshot = name || ""
        error = ""
        level = 0
        hold = 0
        password.text = ""
        flood.source = from
        stage = "armed"
        password.forceActiveFocus()
    }

    function close() {
        if (stage === "filling" || stage === "burst") return
        password.text = ""
        stage = ""
        finished()
    }

    function go() {
        if (stage !== "armed") return
        if (!password.text) { error = "сначала пароль"; password.forceActiveFocus(); return }
        const secret = password.text
        password.text = ""
        error = ""
        hold = 0
        level = 0.04
        stage = "filling"
        const args = rolling ? ["rollback", snapshot] : ["create", "manual"]
        // сначала проверяем пароль. вход у sudo закрывается после одной строки, поэтому
        // с неверным паролем он сразу выходит, а не ждёт вторую попытку
        const once = 'IFS= read -r p; printf "%s\\n" "$p" | sudo -S -k -p "" true 2>/dev/null || exit 77; '
                   + 'printf "%s\\n" "$p" | sudo -S -k -p "" "$@"'
        runner(["sh", "-c", once, "sh", "/usr/local/bin/arven-snapshot"].concat(args), secret, code => {
            if (code === 0) {
                if (ritual.rolling) ritual.rolledBack()
                level = 1
                boom.restart()
            } else {
                ritual.stage = "armed"
                ritual.level = 0
                ritual.error = code === 77 ? "неверный пароль. после трёх ошибок sudo блокируется на 10 минут"
                                           : "не получилось: " + ritual.complaint()
                password.forceActiveFocus()
            }
        })
    }

    // пока не известно, сколько ждать: ползём всё медленнее и не доходим до верха
    Timer { interval: 100; repeat: true; running: ritual.stage === "filling"; onTriggered: if (ritual.level < 0.92) ritual.level += (0.92 - ritual.level) * 0.03 }

    // долилось → дали увидеть → взрыв → новая кнопка
    SequentialAnimation {
        id: boom
        PauseAnimation { duration: 450 }
        ScriptAction { script: { ritual.stage = "burst"; shards.restart() } }
        PauseAnimation { duration: 650 }
        ScriptAction { script: { ritual.stage = "done"; pop.restart() } }
    }

    // кнопку держат — полоса растёт, отпустили — сбрасывается
    NumberAnimation {
        id: holding
        target: ritual
        property: "hold"
        from: 0
        to: 1
        duration: 1500
        running: false
        onFinished: if (ritual.hold >= 1) ritual.go()
    }

    MouseArea { anchors.fill: parent; hoverEnabled: true; enabled: ritual.stage !== "" }   // под цветом ничего не нажимается

    Flood {
        id: flood
        anchors.fill: parent
        on: ritual.stage !== ""
        tint: ritual.tint
    }

    Item {
        id: stageItem
        property real blast: 0
        anchors.fill: parent
        opacity: ritual.stage !== "" ? flood.amount : 0
        focus: true
        Keys.onEscapePressed: ritual.close()

        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: orb.top; bottomMargin: 56 }
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Style.dark
            font.pixelSize: 22
            font.weight: Font.DemiBold
            text: ritual.stage === "done" ? (ritual.rolling ? "Откат готов" : "Снимок сделан")
                : ritual.stage === "armed" ? (ritual.rolling ? "Вернуть систему назад?" : "Запомнить систему как есть?")
                : ritual.rolling ? "Откатываю…" : "Делаю снимок…"
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: orb.top; bottomMargin: 34 }
            visible: ritual.stage === "armed"
            textFormat: Text.PlainText
            color: Style.dark
            opacity: 0.7
            font.pixelSize: 13
            text: ritual.rolling ? ritual.snapshot + " · файлы в /home останутся" : "пять последних снимков хранятся на диске"
        }

        // кольцо удержания
        Canvas {
            anchors.centerIn: orb
            width: orb.width + 36
            height: width
            visible: ritual.hold > 0
            property real value: ritual.hold
            onValueChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.lineWidth = 7
                c.lineCap = "round"
                c.strokeStyle = Style.dark
                c.beginPath()
                c.arc(width / 2, height / 2, width / 2 - 5, -Math.PI / 2, -Math.PI / 2 + value * 2 * Math.PI)
                c.stroke()
            }
        }

        // тёмный ободок, чтобы красная «перезагрузить» не сливалась с фоном
        Rectangle {
            anchors.centerIn: orb
            visible: ritual.stage === "done"
            width: (orb.width + 22) * orb.scale
            height: width
            radius: width / 2
            color: Style.dark
        }

        Orb {
            id: orb
            anchors.centerIn: parent
            visible: ritual.stage !== "burst"
            tint: ritual.tint
            level: ritual.level
            mode: ritual.stage === "filling" ? "filling" : ritual.stage === "done" && ritual.rolling ? "reboot" : "idle"
            label: ritual.stage === "filling" ? Math.round(ritual.level * 100) + "%"
                 : ritual.stage === "done" ? (ritual.rolling ? "Перезагрузить" : "Готово")
                 : ritual.rolling ? "Откатить" : "Снять"
            onPressedChanged: {
                if (!ritual.rolling || ritual.stage !== "armed") return
                if (pressed) holding.restart()
                else if (holding.running) { holding.stop(); ritual.hold = 0 }
            }
            onClicked: {
                if (ritual.stage === "done") {
                    if (ritual.rolling) ritual.reboot()
                    else ritual.close()
                } else if (!ritual.rolling) ritual.go()
            }
        }
        NumberAnimation { id: pop; target: orb; property: "scale"; from: 0.2; to: 1; duration: 420; easing.type: Easing.OutBack }

        // взрыв кнопки: кольцо и осколки
        NumberAnimation { id: shards; target: stageItem; property: "blast"; from: 0; to: 1; duration: 650; easing.type: Easing.OutCubic }
        Rectangle {
            visible: ritual.stage === "burst"
            anchors.centerIn: orb
            width: 190 + 420 * stageItem.blast
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 14 * (1 - stageItem.blast)
            border.color: Style.dark
        }
        Repeater {
            model: ritual.stage === "burst" ? 44 : 0
            Rectangle {
                required property int index
                readonly property real angle: index / 44 * 2 * Math.PI + (index % 4) * 0.09
                readonly property real away: 40 + (90 + (index * 61) % 260) * stageItem.blast
                x: stageItem.width / 2 + Math.cos(angle) * away - width / 2
                y: stageItem.height / 2 + Math.sin(angle) * away - height / 2
                width: (8 + index % 5 * 5) * (1 - stageItem.blast)
                height: width
                radius: width / 2
                color: index % 3 ? Style.dark : Style.text
            }
        }

        Column {
            anchors { horizontalCenter: parent.horizontalCenter; top: orb.bottom; topMargin: 34 }
            spacing: 10
            visible: ritual.stage === "armed"
            ArField {
                id: password
                anchors.horizontalCenter: parent.horizontalCenter
                width: 240
                echoMode: TextInput.Password
                placeholderText: "пароль"
                horizontalAlignment: TextInput.AlignHCenter
                onAccepted: if (!ritual.rolling) ritual.go()
                Keys.onEscapePressed: ritual.close()
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(ritual.width - 40, 440)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                color: Style.dark
                font.pixelSize: 13
                text: ritual.error || (ritual.rolling ? "держите кнопку, чтобы откатить" : "")
            }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
            visible: ritual.stage === "armed" || (ritual.stage === "done" && ritual.rolling)
            text: ritual.stage === "done" ? "позже" : "отмена"
            color: Style.dark
            font.pixelSize: 14
            font.underline: later.containsMouse
            MouseArea { id: later; anchors.fill: parent; anchors.margins: -10; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ritual.close() }
        }
    }
}
