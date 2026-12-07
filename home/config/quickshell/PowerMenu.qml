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

        readonly property var actions: [
            { id: "lock",      label: "Lock",      icon: "󰌾", danger: false },
            { id: "logout",    label: "Logout",    icon: "󰍃", danger: false },
            { id: "suspend",   label: "Suspend",   icon: "󰤄", danger: false },
            { id: "hibernate", label: "Hibernate", icon: "󰋊", danger: false },
            { id: "reboot",    label: "Reboot",    icon: "󰜉", danger: false },
            { id: "shutdown",  label: "Shutdown",  icon: "󰐥", danger: true }
        ]

        function runAction(actionId) {
            powerLoader.shell.closePopups()
            if (actionId === "lock") {
                Quickshell.execDetached(["qs-lock"])
            } else if (actionId === "logout") {
                if (Hyprland.usingLua)
                    Hyprland.dispatch("hl.dsp.exit()")
                else
                    Hyprland.dispatch("exit")
            } else if (actionId === "suspend") {
                Quickshell.execDetached(["systemctl", "suspend"])
            } else if (actionId === "hibernate") {
                Quickshell.execDetached(["systemctl", "hibernate"])
            } else if (actionId === "reboot") {
                Quickshell.execDetached(["systemctl", "reboot"])
            } else if (actionId === "shutdown") {
                Quickshell.execDetached(["systemctl", "poweroff"])
            }
        }

        implicitWidth: pwrRow.implicitWidth + 20
        implicitHeight: 104

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: Qt.rgba(powerLoader.shell.colContainer.r, powerLoader.shell.colContainer.g, powerLoader.shell.colContainer.b, 0.80)
            border.color: Qt.rgba(powerLoader.shell.colPrimary.r, powerLoader.shell.colPrimary.g, powerLoader.shell.colPrimary.b, 0.55)
            border.width: 1

            focus: true
            Component.onCompleted: forceActiveFocus()

            Keys.onEscapePressed: powerLoader.shell.closePopups()
            Keys.onReturnPressed: powerWin.runAction(powerWin.actions[powerWin.selectedIndex].id)
            Keys.onEnterPressed: powerWin.runAction(powerWin.actions[powerWin.selectedIndex].id)
            Keys.onLeftPressed: powerWin.selectedIndex = (powerWin.selectedIndex + 5) % 6
            Keys.onRightPressed: powerWin.selectedIndex = (powerWin.selectedIndex + 1) % 6
            Keys.onTabPressed: event => {
                powerWin.selectedIndex = (powerWin.selectedIndex + 1) % 6
                event.accepted = true
            }
            Keys.onBacktabPressed: event => {
                powerWin.selectedIndex = (powerWin.selectedIndex + 5) % 6
                event.accepted = true
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_L) { powerWin.runAction("lock"); event.accepted = true }
                else if (event.key === Qt.Key_E) { powerWin.runAction("logout"); event.accepted = true }
                else if (event.key === Qt.Key_S) { powerWin.runAction("suspend"); event.accepted = true }
                else if (event.key === Qt.Key_H) { powerWin.runAction("hibernate"); event.accepted = true }
                else if (event.key === Qt.Key_R) { powerWin.runAction("reboot"); event.accepted = true }
                else if (event.key === Qt.Key_P) { powerWin.runAction("shutdown"); event.accepted = true }
            }

            RowLayout {
                id: pwrRow
                anchors.centerIn: parent
                spacing: 6

                Repeater {
                    model: powerWin.actions

                    delegate: Rectangle {
                        id: pwrTile
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: powerWin.selectedIndex === index
                        readonly property color accent: modelData.danger ? powerLoader.shell.colError : powerLoader.shell.colPrimary

                        Layout.preferredWidth: 84
                        Layout.preferredHeight: 84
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
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 26
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: pwrTile.modelData.label
                                color: pwrTile.isSelected ? pwrTile.accent : powerLoader.shell.colMuted
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: pwrTile.isSelected ? Font.Medium : Font.Normal
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: powerWin.selectedIndex = pwrTile.index
                            onClicked: powerWin.runAction(pwrTile.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
