import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../ui"

// «Новый год»: один переключатель на всё, под ним каждое украшение отдельно.
// Изменения применяются сразу.
ScrollView {
    id: page
    property var app
    property var holiday: ({})
    readonly property string mode: holiday.mode || "auto"
    readonly property bool on: mode === "on" || (mode === "auto" && Season.inSeason)
    contentWidth: availableWidth
    clip: true

    onAppChanged: if (app) holiday = Object.assign({}, app.values.holiday)

    function change(key, value) {
        app.values.holiday[key] = value
        holiday = Object.assign({}, app.values.holiday)
        saving.restart()
    }
    // если прошлое сохранение ещё идёт, ждём: иначе быстрый щелчок потеряется
    Timer {
        id: saving
        interval: 250
        onTriggered: if (page.app.status === "Применяю…") restart(); else page.app.apply()
    }

    readonly property var parts: [
        ["snow", "Снег", "идёт по обоям, внизу копится сугроб"],
        ["snowmen", "Снежки и снеговики", "ведите по сугробу с зажатой кнопкой; правая кнопка убирает"],
        ["garland", "Гирлянда", "на панели и в доке"],
        ["tiles", "Зимние плитки", "снежные шапки и ёлочный шар с часами в «Пуске»"],
        ["blizzard", "Метель", "перед блокировкой вместо водопада"],
        ["hat", "Шапка", "на компьютере в разделе «Система»"]
    ]

    component Card: Rectangle {
        property alias title: name.text
        property alias note: hint.text
        property alias checked: toggle.checked
        property bool first: false
        property bool last: false
        signal flipped(bool value)
        Layout.fillWidth: true
        implicitHeight: Math.max(64, texts.implicitHeight + 28)
        color: Style.card
        radius: 6
        topLeftRadius: first ? 28 : 6
        topRightRadius: first ? 28 : 6
        bottomLeftRadius: last ? 28 : 6
        bottomRightRadius: last ? 28 : 6
        Column {
            id: texts
            anchors { left: parent.left; right: toggle.left; leftMargin: 24; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text { id: name; width: parent.width; color: Style.text; font.pixelSize: 14; wrapMode: Text.Wrap }
            Text { id: hint; width: parent.width; color: Style.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
        }
        ArSwitch {
            id: toggle
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            onToggled: parent.flipped(checked)
        }
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: 2

        Card {
            first: true
            last: true
            title: "Новогоднее оформление"
            note: page.mode === "auto" ? "по календарю: с 1 декабря по 15 января"
                : page.mode === "on" ? "всегда украшено" : "выключено"
            checked: page.on
            onFlipped: value => page.change("mode", value ? "on" : "off")
        }
        ArButton {
            visible: page.mode !== "auto"
            text: "Вернуть по календарю"
            Layout.topMargin: 8
            onClicked: page.change("mode", "auto")
        }
        Item { implicitHeight: 14; visible: page.on }
        Repeater {
            model: page.on ? page.parts : []
            Card {
                required property var modelData
                required property int index
                first: index === 0
                last: index === page.parts.length - 1
                title: modelData[1]
                note: modelData[2]
                checked: page.holiday[modelData[0]] !== false
                onFlipped: value => page.change(modelData[0], value)
            }
        }
        Text {
            visible: page.app !== undefined && page.app !== null && page.app.status !== ""
            text: page.app ? page.app.status : ""
            color: Style.muted
            font.pixelSize: 13
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.topMargin: 10
        }
    }
}
