import QtQuick
import "ui"

// Снег на обоях одного экрана.
SnowField {
    property var shell
    property string output: ""
    readonly property var space: shell.workspaces[output]
    // окно почти во весь экран закрывает обои: не тратим процессор
    running: !(space && space.windows.some(win => win.space === space.current && win.w >= 0.98 && win.h >= 0.9))
    snowmen: Season.snowmen
    scarf: Style.danger
    // сугроб лежит на панели, а не под ней
    floorY: {
        const panel = shell.settings.panel
        if (shell.docked || panel.position === "top") return height
        return height - panel.height - (panel.mode === "solid" ? 0 : 3)
    }
}
