import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: shortcutsLoader
    required property var shell

    active: shell.activePopup === "shortcuts"

    PanelWindow {
        id: shortcutsWin

        screen: shortcutsLoader.shell.activePopupScreen || shortcutsLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        property string query: ""

        readonly property var allShortcuts: [
            // System & Shell
            { cat: "System & Shell", keys: "SUPER + Space", desc: "App Launcher & Calculator" },
            { cat: "System & Shell", keys: "SUPER + Return", desc: "Open Foot terminal" },
            { cat: "System & Shell", keys: "SUPER + N", desc: "Toggle Control Center" },
            { cat: "System & Shell", keys: "SUPER + C", desc: "Clipboard history" },
            { cat: "System & Shell", keys: "ALT + Tab", desc: "Window switcher" },
            { cat: "System & Shell", keys: "SUPER + .", desc: "Emoji picker" },
            { cat: "System & Shell", keys: "SUPER + W", desc: "Wallpaper & Matugen theme picker" },
            { cat: "System & Shell", keys: "SUPER + L", desc: "Lock screen" },
            { cat: "System & Shell", keys: "SUPER + Shift + Q", desc: "Power menu" },
            { cat: "System & Shell", keys: "SUPER + Shift + R", desc: "Reload Hyprland config" },
            { cat: "System & Shell", keys: "SUPER + /", desc: "Show this shortcuts cheat sheet" },

            // Screenshots, OCR & Recording
            { cat: "Capture & Tools", keys: "Print", desc: "Screenshot output to clipboard" },
            { cat: "Capture & Tools", keys: "ALT + Print", desc: "Screenshot active window to clipboard" },
            { cat: "Capture & Tools", keys: "SUPER + Shift + S", desc: "Screenshot region -> Swappy editor" },
            { cat: "Capture & Tools", keys: "SUPER + Shift + O", desc: "OCR region (PL/EN) -> clipboard" },
            { cat: "Capture & Tools", keys: "SUPER + Shift + C", desc: "Color picker -> clipboard" },
            { cat: "Capture & Tools", keys: "SUPER + R", desc: "Record region (or stop recording)" },
            { cat: "Capture & Tools", keys: "SUPER + ALT + R", desc: "Record screen (or stop recording)" },

            // Windows & Layout
            { cat: "Windows & Layout", keys: "SUPER + Q", desc: "Close active window" },
            { cat: "Windows & Layout", keys: "SUPER + F", desc: "Toggle fullscreen" },
            { cat: "Windows & Layout", keys: "SUPER + V", desc: "Toggle floating" },
            { cat: "Windows & Layout", keys: "SUPER + P", desc: "Toggle split orientation" },
            { cat: "Windows & Layout", keys: "SUPER + Arrows", desc: "Move focus" },
            { cat: "Windows & Layout", keys: "SUPER + Shift + Arrows", desc: "Move window" },
            { cat: "Windows & Layout", keys: "SUPER + Ctrl + Arrows", desc: "Resize window" },
            { cat: "Windows & Layout", keys: "SUPER + LMB / RMB", desc: "Drag / resize window with mouse" },

            // Workspaces & Monitors
            { cat: "Workspaces & Monitors", keys: "SUPER + 1..9", desc: "Switch to workspace 1..9" },
            { cat: "Workspaces & Monitors", keys: "SUPER + Shift + 1..9", desc: "Move window to workspace 1..9" },
            { cat: "Workspaces & Monitors", keys: "SUPER + Tab", desc: "Switch to previous workspace" },
            { cat: "Workspaces & Monitors", keys: "SUPER + `", desc: "Toggle scratchpad" },
            { cat: "Workspaces & Monitors", keys: "SUPER + Shift + `", desc: "Send window to scratchpad" },
            { cat: "Workspaces & Monitors", keys: "SUPER + ALT + ←/→", desc: "Move window to left/right monitor" },
            { cat: "Workspaces & Monitors", keys: "SUPER + Shift + ALT + ←/→", desc: "Move workspace to left/right monitor" },
            { cat: "Workspaces & Monitors", keys: "3-finger swipe", desc: "Switch workspaces on touchpad" }
        ]

        readonly property var filteredRows: {
            const q = query.trim().toLowerCase()
            const rows = []
            let lastCat = ""
            for (let i = 0; i < allShortcuts.length; i++) {
                const it = allShortcuts[i]
                if (q.length > 0
                        && it.keys.toLowerCase().indexOf(q) === -1
                        && it.desc.toLowerCase().indexOf(q) === -1
                        && it.cat.toLowerCase().indexOf(q) === -1)
                    continue
                if (it.cat !== lastCat) {
                    rows.push({ isHeader: true, title: it.cat })
                    lastCat = it.cat
                }
                rows.push({ isHeader: false, keys: it.keys, desc: it.desc })
            }
            return rows
        }

        implicitWidth: Math.min(642, screen ? screen.width - 48 : 642)
        implicitHeight: Math.min(520, screen ? screen.height - 80 : 520)

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 16
            color: shortcutsLoader.shell.colGlass

            HyprBorder {
                shell: shortcutsLoader.shell
                radius: 16
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Header / Search bar
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: "󰌌"
                            color: shortcutsLoader.shell.colPrimary
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 20
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: filterInput.text.length === 0
                                text: "Filter shortcuts..."
                                color: shortcutsLoader.shell.colMuted
                                font.family: "Inter"
                                font.pixelSize: 18
                            }

                            TextInput {
                                id: filterInput
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                color: shortcutsLoader.shell.colText
                                selectionColor: shortcutsLoader.shell.colPrimary
                                selectedTextColor: shortcutsLoader.shell.colOnPrimary
                                font.family: "Inter"
                                font.pixelSize: 18
                                clip: true
                                focus: true

                                Component.onCompleted: forceActiveFocus()

                                onTextChanged: shortcutsWin.query = text

                                Keys.onEscapePressed: shortcutsLoader.shell.closePopups()
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
                                        filterInput.text = ""
                                        event.accepted = true
                                    }
                                }
                            }
                        }

                        Text {
                            text: "ESC"
                            color: shortcutsLoader.shell.colMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(shortcutsLoader.shell.colOutline.r, shortcutsLoader.shell.colOutline.g, shortcutsLoader.shell.colOutline.b, 0.45)
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 10
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: shortcutsWin.filteredRows

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    delegate: Item {
                        required property var modelData
                        width: ListView.view.width
                        height: modelData.isHeader ? 30 : 34

                        Text {
                            visible: modelData.isHeader
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            text: modelData.title || ""
                            color: shortcutsLoader.shell.colPrimary
                            font.family: "Inter"
                            font.pixelSize: 13
                            font.bold: true
                        }

                        RowLayout {
                            visible: !modelData.isHeader
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 12

                            Rectangle {
                                Layout.preferredHeight: 26
                                Layout.preferredWidth: Math.max(176, keyLbl.implicitWidth + 16)
                                radius: 7
                                color: shortcutsLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: Qt.rgba(shortcutsLoader.shell.colOutline.r, shortcutsLoader.shell.colOutline.g, shortcutsLoader.shell.colOutline.b, 0.6)

                                Text {
                                    id: keyLbl
                                    anchors.centerIn: parent
                                    text: modelData.keys || ""
                                    color: shortcutsLoader.shell.colText
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.desc || ""
                                color: shortcutsLoader.shell.colMuted
                                font.family: "Inter"
                                font.pixelSize: 14
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
