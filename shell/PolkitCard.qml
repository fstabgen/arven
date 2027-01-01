import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "ui"

// Карточка запроса пароля. Сам запрос (flow) приходит от агента polkit.
Rectangle {
    id: card
    property var flow: null
    property string icon: ""
    readonly property bool waiting: flow !== null && flow.isResponseRequired

    implicitWidth: 400
    implicitHeight: content.implicitHeight + 48
    radius: 28
    color: Style.card
    border.width: 1
    border.color: Style.line

    function send() {
        if (!waiting) return
        flow.submit(password.text)
        password.text = ""
    }
    function cancel() {
        if (flow) flow.cancelAuthenticationRequest()
    }

    // щелчок по самой карточке не должен долетать до затемнения под ней
    MouseArea { anchors.fill: parent }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
        spacing: 12

        Image {
            visible: card.icon !== ""
            source: card.icon
            sourceSize: Qt.size(48, 48)
            Layout.alignment: Qt.AlignHCenter
        }
        Text {
            text: "Нужен пароль"
            color: Style.text
            font.pixelSize: 22
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignHCenter
        }
        Text {
            text: card.flow ? card.flow.message : ""
            color: Style.text
            font.pixelSize: 14
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        Text {
            text: card.flow ? card.flow.actionId : ""
            color: Style.muted
            font.pixelSize: 11
            elide: Text.ElideMiddle
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        // кто подтверждает, если администраторов несколько
        Flow {
            visible: card.flow !== null && card.flow.identities.length > 1
            spacing: 6
            Layout.fillWidth: true
            Repeater {
                model: card.flow ? card.flow.identities : []
                ArButton {
                    required property var modelData
                    text: modelData.displayName || modelData.string
                    active: card.flow !== null && card.flow.selectedIdentity === modelData
                    onClicked: card.flow.selectedIdentity = modelData
                }
            }
        }
        ArField {
            id: password
            enabled: card.waiting
            echoMode: card.flow && card.flow.responseVisible ? TextInput.Normal : TextInput.Password
            // PAM спрашивает по-английски; свои вопросы (код из телефона и т. п.) показываем как есть
            readonly property string asked: card.waiting ? card.flow.inputPrompt.replace(/:\s*$/, "") : ""
            placeholderText: !card.waiting ? "Проверяю…" : /^(password)?$/i.test(asked) ? "Пароль" : asked
            Layout.fillWidth: true
            onAccepted: card.send()
            onEnabledChanged: if (enabled) forceActiveFocus()
            Component.onCompleted: forceActiveFocus()
            Keys.onEscapePressed: card.cancel()
        }
        Text {
            readonly property string extra: card.flow ? card.flow.supplementaryMessage : ""
            visible: text !== ""
            text: extra !== "" ? extra : card.flow && card.flow.failed ? "Неверный пароль, попробуйте ещё раз" : ""
            color: card.flow && (card.flow.supplementaryIsError || card.flow.failed) ? Style.danger : Style.muted
            font.pixelSize: 13
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        RowLayout {
            spacing: 8
            Layout.alignment: Qt.AlignRight
            ArButton { text: "Отмена"; onClicked: card.cancel() }
            ArButton { text: "Подтвердить"; primary: true; enabled: card.waiting; onClicked: card.send() }
        }
    }
    // Escape работает и пока идёт проверка, когда поле выключено
    Shortcut { sequences: ["Escape"]; onActivated: card.cancel() }
}
