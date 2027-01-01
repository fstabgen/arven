import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import Quickshell.Wayland
import "ui"

// Агент polkit: без него программы, которым нужны права, молча получают отказ.
Scope {
    PolkitAgent {
        id: agent
        // агент в сессии может быть только один
        Component.onCompleted: Qt.callLater(() => {
            if (!isRegistered) console.warn("polkit: агент Arven не зарегистрирован, возможно, уже запущен другой")
        })
    }

    LazyLoader {
        active: agent.isActive

        PanelWindow {
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "#99000000"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "arven-polkit"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            PolkitCard {
                anchors.centerIn: parent
                flow: agent.flow
                icon: agent.flow && agent.flow.iconName ? Quickshell.iconPath(agent.flow.iconName, true) : ""
            }
        }
    }
}
