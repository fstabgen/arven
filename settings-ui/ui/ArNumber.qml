import QtQuick
import "Style.js" as Style

// Число с кнопками − и +.
Row {
    id: stepper
    property int value
    property int from: 0
    property int to: 100
    property int step: 1
    signal edited(int value)
    spacing: 4

    function set(next) {
        value = Math.max(from, Math.min(to, next))
        edited(value)
    }

    ArButton { text: "−"; implicitWidth: 36; leftPadding: 0; rightPadding: 0; onClicked: stepper.set(stepper.value - stepper.step) }
    ArField {
        width: 72
        horizontalAlignment: TextInput.AlignHCenter
        text: stepper.value
        validator: IntValidator { bottom: stepper.from; top: stepper.to }
        onEditingFinished: stepper.set(parseInt(text))
    }
    ArButton { text: "+"; implicitWidth: 36; leftPadding: 0; rightPadding: 0; onClicked: stepper.set(stepper.value + stepper.step) }
}
