import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

LazyLoader {
    id: powerLoader
    required property var shell

    active: shell.activePopup === "power"

    PanelWindow {
        id: powerWin

        screen: powerLoader.shell.activePopupScreen || powerLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        property int selectedIndex: 0

        function indexUnder(rootX, rootY) {
            if (rootX < 0 || rootY < 0)
                return -1
            const local = pwrRow.mapFromItem(pwrCard, rootX, rootY)
            if (local.x < 0 || local.y < 0 || local.x >= pwrRow.width || local.y >= pwrRow.height)
                return -1
            const stride = 110 + 4
            const idx = Math.floor(local.x / stride)
            return (idx >= 0 && idx < actions.length) ? idx : -1
        }

        function lockKeyboard() {
            pwrHover.lockKeyboard()
        }

        readonly property var actions: [
            { id: "lock",      label: "Lock",      icon: "󰌾", danger: false },
            { id: "logout",    label: "Logout",    icon: "󰍃", danger: false },
            { id: "suspend",   label: "Suspend",   icon: "󰤄", danger: false },
            { id: "reboot",    label: "Reboot",    icon: "󰜉", danger: false },
            { id: "shutdown",  label: "Shutdown",  icon: "󰐥", danger: true }
        ]

        function runAction(actionId) {
            powerLoader.shell.closePopups()
            if (actionId === "lock") {
                Quickshell.execDetached(["qs-lock"])
            } else if (actionId === "logout") {
                if (Quickshell.env("UWSM_FINALIZE_VARNAMES") !== "") {
                    Quickshell.execDetached(["uwsm", "stop"])
                } else if (Hyprland.usingLua) {
                    Hyprland.dispatch("hl.dsp.exit()")
                } else {
                    Hyprland.dispatch("exit")
                }
            } else if (actionId === "suspend") {
                Quickshell.execDetached(["systemctl", "suspend"])
            } else if (actionId === "reboot") {
                Quickshell.execDetached(["systemctl", "reboot"])
            } else if (actionId === "shutdown") {
                Quickshell.execDetached(["systemctl", "poweroff"])
            }
        }

        implicitWidth: pwrRow.implicitWidth + 18
        implicitHeight: 124

        Rectangle {
            id: pwrCard
            anchors.fill: parent
            anchors.margins: 1
            radius: powerLoader.shell.radiusPanel
            color: powerLoader.shell.colGlass

            HyprBorder {
                shell: powerLoader.shell
                radius: powerLoader.shell.radiusPanel
            }

            PointerHoverGuard {
                id: pwrHover
                indexAtPoint: (x, y) => powerWin.indexUnder(x, y)
                onHoveredIndex: idx => {
                    powerWin.selectedIndex = idx
                }
            }

            focus: true
            Component.onCompleted: forceActiveFocus()

            Keys.onEscapePressed: powerLoader.shell.closePopups()
            Keys.onReturnPressed: powerWin.runAction(powerWin.actions[powerWin.selectedIndex].id)
            Keys.onEnterPressed: powerWin.runAction(powerWin.actions[powerWin.selectedIndex].id)
            Keys.onLeftPressed: {
                powerWin.lockKeyboard()
                const n = powerWin.actions.length
                powerWin.selectedIndex = (powerWin.selectedIndex + n - 1) % n
            }
            Keys.onRightPressed: {
                powerWin.lockKeyboard()
                powerWin.selectedIndex = (powerWin.selectedIndex + 1) % powerWin.actions.length
            }
            Keys.onTabPressed: event => {
                powerWin.lockKeyboard()
                powerWin.selectedIndex = (powerWin.selectedIndex + 1) % powerWin.actions.length
                event.accepted = true
            }
            Keys.onBacktabPressed: event => {
                powerWin.lockKeyboard()
                const n = powerWin.actions.length
                powerWin.selectedIndex = (powerWin.selectedIndex + n - 1) % n
                event.accepted = true
            }
            Keys.onPressed: event => {
                if (event.modifiers !== Qt.NoModifier)
                    return
                if (event.key === Qt.Key_L) { powerWin.runAction("lock"); event.accepted = true }
                else if (event.key === Qt.Key_E) { powerWin.runAction("logout"); event.accepted = true }
                else if (event.key === Qt.Key_S) { powerWin.runAction("suspend"); event.accepted = true }
                else if (event.key === Qt.Key_R) { powerWin.runAction("reboot"); event.accepted = true }
                else if (event.key === Qt.Key_P) { powerWin.runAction("shutdown"); event.accepted = true }
            }

            RowLayout {
                id: pwrRow
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: powerWin.actions

                    delegate: Rectangle {
                        id: pwrTile
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: powerWin.selectedIndex === index
                        readonly property color accent: modelData.danger ? powerLoader.shell.colError : powerLoader.shell.colPrimary

                        Layout.preferredWidth: 110
                        Layout.preferredHeight: 104
                        radius: 10
                        color: isSelected
                            ? Qt.rgba(accent.r, accent.g, accent.b, 0.22)
                            : "transparent"

                        Behavior on color { ColorAnimation { duration: 110 } }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: pwrTile.modelData.icon
                                color: pwrTile.isSelected
                                    ? pwrTile.accent
                                    : (pwrTile.modelData.danger ? powerLoader.shell.colError : powerLoader.shell.colText)
                                font.family: powerLoader.shell.fontMono
                                font.pixelSize: 36
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: pwrTile.modelData.label
                                color: pwrTile.isSelected ? pwrTile.accent : powerLoader.shell.colMuted
                                font.family: powerLoader.shell.fontSans
                                font.pixelSize: 16
                                font.weight: pwrTile.isSelected ? Font.Medium : Font.Normal
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: powerWin.runAction(pwrTile.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
