import QtQuick
import QtQuick.Layouts
import "ui"
import "js/Calendar.js" as Calendar

// Календарь на месяц, события на выбранный день и ближайшие события из настроек.
ColumnLayout {
    id: menu
    property var shell
    signal closeRequested()
    spacing: 10

    property date now: new Date()
    property int viewYear: now.getFullYear()
    property int viewMonth: now.getMonth()
    property string selected: Calendar.key(now)
    property string notice: ""

    readonly property string todayText: Calendar.key(now)
    readonly property var events: (shell && shell.settings && shell.settings.calendar && shell.settings.calendar.events)
                                 ? shell.settings.calendar.events : []
    readonly property var cells: Calendar.grid(viewYear, viewMonth)
    readonly property var marked: Calendar.marks(events)
    readonly property var selectedDay: Calendar.eventsOn(events, selected)
    readonly property var upcoming: Calendar.upcoming(events, todayText, 8).filter(event => event.date !== selected)

    function shift(delta) {
        const next = new Date(viewYear, viewMonth + delta, 1)
        viewYear = next.getFullYear()
        viewMonth = next.getMonth()
    }
    function goToday() {
        const date = new Date()
        viewYear = date.getFullYear()
        viewMonth = date.getMonth()
        selected = Calendar.key(date)
    }
    function pick(cell) {
        selected = cell.date
        if (!cell.current) {
            const parts = cell.date.split("-")
            viewYear = Number(parts[0])
            viewMonth = Number(parts[1]) - 1
        }
    }
    function addEvent(title, time) {
        const next = Calendar.add(events, title, selected, time)
        if (next === null) {
            notice = "нужно название; время — как 09:30"
            return false
        }
        shell.save(s => { s.calendar.events = next })
        notice = ""
        return true
    }
    function removeEvent(event) {
        const next = Calendar.remove(events, event)
        shell.save(s => { s.calendar.events = next })
    }

    // ── шапка месяца ──
    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        ArButton {
            implicitHeight: 32
            implicitWidth: 36
            leftPadding: 0
            rightPadding: 0
            text: "‹"
            onClicked: menu.shift(-1)
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: Calendar.title(menu.viewYear, menu.viewMonth)
            color: Style.text
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
        ArButton {
            implicitHeight: 32
            implicitWidth: 36
            leftPadding: 0
            rightPadding: 0
            text: "›"
            onClicked: menu.shift(1)
        }
        ArButton {
            implicitHeight: 32
            text: "сегодня"
            onClicked: menu.goToday()
        }
    }

    // ── сетка месяца с понедельника ──
    Grid {
        Layout.alignment: Qt.AlignHCenter
        columns: 7
        columnSpacing: 2
        rowSpacing: 2
        Repeater {
            model: ["пн", "вт", "ср", "чт", "пт", "сб", "вс"]
            Text {
                required property string modelData
                width: 44
                height: 20
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: Style.muted
                font.pixelSize: 11
            }
        }
        Repeater {
            model: menu.cells
            Rectangle {
                id: cell
                required property var modelData
                readonly property bool today: modelData.date === menu.todayText
                readonly property bool picked: modelData.date === menu.selected
                readonly property bool marked: !!menu.marked[modelData.date]
                width: 44
                height: 34
                radius: 12
                color: picked ? Style.accent : cellArea.containsMouse ? Style.hover : "transparent"
                border.width: today && !picked ? 1 : 0
                border.color: Style.accent
                opacity: modelData.current ? 1 : 0.35
                Text {
                    anchors.centerIn: parent
                    text: cell.modelData.day
                    color: cell.picked ? Style.onAccent : Style.text
                    font.pixelSize: 13
                    font.weight: cell.today || cell.picked ? Font.Bold : Font.Normal
                }
                Rectangle {
                    visible: cell.marked
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                    width: 4
                    height: 4
                    radius: 2
                    color: cell.picked ? Style.onAccent : Style.accent
                }
                MouseArea {
                    id: cellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: menu.pick(cell.modelData)
                }
            }
        }
    }

    // ── события выбранного дня ──
    Text {
        visible: menu.selectedDay.length > 0
        Layout.fillWidth: true
        text: "События на " + Calendar.dayLabel(menu.selected, menu.todayText)
        color: Style.accent
        font.pixelSize: 12
        font.weight: Font.Bold
    }
    Repeater {
        model: menu.selectedDay
        RowLayout {
            id: selectedRow
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: selectedRow.modelData.time || "весь день"
                color: Style.muted
                font.pixelSize: 12
                Layout.preferredWidth: 62
            }
            Text {
                Layout.fillWidth: true
                text: selectedRow.modelData.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Style.text
                font.pixelSize: 13
            }
            ArButton {
                implicitHeight: 28
                implicitWidth: 32
                leftPadding: 0
                rightPadding: 0
                text: "×"
                onClicked: menu.removeEvent(selectedRow.modelData)
            }
        }
    }

    // ── ближайшие события других дней ──
    Text {
        visible: menu.upcoming.length > 0
        Layout.fillWidth: true
        Layout.topMargin: 2
        text: "Ближайшие"
        color: Style.accent
        font.pixelSize: 12
        font.weight: Font.Bold
    }
    Repeater {
        model: menu.upcoming
        RowLayout {
            id: nextRow
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: Calendar.dayLabel(nextRow.modelData.date, menu.todayText)
                color: Style.muted
                font.pixelSize: 12
                Layout.preferredWidth: 78
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: nextRow.modelData.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Style.text
                font.pixelSize: 13
            }
            Text {
                visible: nextRow.modelData.time !== ""
                text: nextRow.modelData.time
                color: Style.muted
                font.pixelSize: 12
            }
            ArButton {
                implicitHeight: 28
                implicitWidth: 32
                leftPadding: 0
                rightPadding: 0
                text: "×"
                onClicked: menu.removeEvent(nextRow.modelData)
            }
        }
    }
    Text {
        visible: menu.selectedDay.length === 0 && menu.upcoming.length === 0
        text: "событий пока нет"
        color: Style.muted
        font.pixelSize: 13
    }

    // ── добавить событие на выбранный день ──
    Text {
        Layout.topMargin: 2
        Layout.fillWidth: true
        text: "Новое событие на " + Calendar.dayLabel(menu.selected, menu.todayText)
        color: Style.muted
        font.pixelSize: 12
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        ArField {
            id: titleField
            Layout.fillWidth: true
            placeholderText: "название"
            onAccepted: if (timeField.text.trim() === "" || /^([01]?\d|2[0-3]):[0-5]\d$/.test(timeField.text.trim()))
                            if (menu.addEvent(titleField.text, timeField.text)) { titleField.text = ""; timeField.text = "" }
        }
        ArField {
            id: timeField
            Layout.preferredWidth: 68
            placeholderText: "чч:мм"
            onAccepted: if (menu.addEvent(titleField.text, timeField.text)) { titleField.text = ""; timeField.text = "" }
        }
        ArButton {
            primary: true
            implicitHeight: 36
            text: "Добавить"
            onClicked: if (menu.addEvent(titleField.text, timeField.text)) { titleField.text = ""; timeField.text = "" }
        }
    }
    Text {
        visible: menu.notice !== ""
        Layout.fillWidth: true
        text: menu.notice
        color: "#E0707A"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
}
