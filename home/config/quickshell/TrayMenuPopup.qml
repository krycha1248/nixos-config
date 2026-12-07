import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: trayMenuLoader
    required property var shell

    active: shell.activePopup === "tray-menu" && shell.activeTrayMenu !== null

    PanelWindow {
        id: trayMenuWin

        property var menuStack: []
        readonly property var currentMenu: menuStack.length > 0
            ? menuStack[menuStack.length - 1].handle
            : trayMenuLoader.shell.activeTrayMenu

        Connections {
            target: trayMenuLoader.shell
            function onActiveTrayMenuChanged() {
                trayMenuWin.menuStack = []
            }
        }

        QsMenuOpener {
            id: menuOpener
            menu: trayMenuWin.currentMenu
        }

        screen: trayMenuLoader.shell.activePopupScreen || trayMenuLoader.shell.focusedScreen()

        anchors {
            top: true
            right: true
        }

        margins {
            top: 8
            right: Math.max(8, trayMenuLoader.shell.trayMenuRightMargin)
        }

        implicitWidth: 240
        implicitHeight: Math.max(44, menuCol.implicitHeight + 16)
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: Qt.rgba(trayMenuLoader.shell.colContainer.r, trayMenuLoader.shell.colContainer.g, trayMenuLoader.shell.colContainer.b, 0.78)
            border.color: Qt.rgba(trayMenuLoader.shell.colPrimary.r, trayMenuLoader.shell.colPrimary.g, trayMenuLoader.shell.colPrimary.b, 0.85)
            border.width: 2

            focus: true
            Keys.onEscapePressed: {
                if (trayMenuWin.menuStack.length > 0) {
                    const next = trayMenuWin.menuStack.slice(0, -1)
                    trayMenuWin.menuStack = next
                } else {
                    trayMenuLoader.shell.closePopups()
                }
            }

            ColumnLayout {
                id: menuCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 3

                // Back button when inside a submenu
                Rectangle {
                    visible: trayMenuWin.menuStack.length > 0
                    Layout.fillWidth: true
                    height: 32
                    radius: 7
                    color: backArea.containsMouse ? trayMenuLoader.shell.colContainerHigh : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: "‹"
                            color: trayMenuLoader.shell.colPrimary
                            font.pixelSize: 16
                            font.bold: true
                        }

                        Text {
                            Layout.fillWidth: true
                            text: trayMenuWin.menuStack.length > 0 ? trayMenuWin.menuStack[trayMenuWin.menuStack.length - 1].title : "Back"
                            color: trayMenuLoader.shell.colPrimary
                            font.family: "Inter"
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: backArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: trayMenuWin.menuStack = trayMenuWin.menuStack.slice(0, -1)
                    }
                }

                Rectangle {
                    visible: trayMenuWin.menuStack.length > 0
                    Layout.fillWidth: true
                    height: 1
                    color: trayMenuLoader.shell.colOutline
                }

                Text {
                    visible: !menuOpener.children || menuOpener.children.values.length === 0
                    Layout.fillWidth: true
                    Layout.margins: 8
                    horizontalAlignment: Text.AlignHCenter
                    text: "Loading menu..."
                    color: trayMenuLoader.shell.colMuted
                    font.family: "Inter"
                    font.pixelSize: 12
                }

                Repeater {
                    model: menuOpener.children ? menuOpener.children.values : []

                    delegate: Item {
                        id: entryWrap
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: modelData.isSeparator ? 9 : 34

                        // Separator line
                        Rectangle {
                            visible: entryWrap.modelData.isSeparator
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            height: 1
                            color: Qt.rgba(trayMenuLoader.shell.colOutline.r, trayMenuLoader.shell.colOutline.g, trayMenuLoader.shell.colOutline.b, 0.75)
                        }

                        // Clickable entry
                        Rectangle {
                            visible: !entryWrap.modelData.isSeparator
                            anchors.fill: parent
                            radius: 8
                            color: (entryWrap.modelData.enabled && itemArea.containsMouse)
                                ? trayMenuLoader.shell.colContainerHigh
                                : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                // Checkbox / Radio indicator
                                Text {
                                    visible: entryWrap.modelData.buttonType !== QsMenuButtonType.None
                                    text: {
                                        const checked = entryWrap.modelData.checkState === Qt.Checked
                                        if (entryWrap.modelData.buttonType === QsMenuButtonType.RadioButton)
                                            return checked ? "󰄯" : "󰄰"
                                        return checked ? "󰄲" : "󰄱"
                                    }
                                    color: entryWrap.modelData.checkState === Qt.Checked
                                        ? trayMenuLoader.shell.colPrimary
                                        : trayMenuLoader.shell.colMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                }

                                // Optional item icon
                                Image {
                                    visible: !!(entryWrap.modelData.icon && entryWrap.modelData.icon.length > 0 && status !== Image.Error)
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    source: entryWrap.modelData.icon || ""
                                    sourceSize.width: 20
                                    sourceSize.height: 20
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }

                                // Label
                                Text {
                                    Layout.fillWidth: true
                                    text: (entryWrap.modelData.text || "").replace(/&([^&])/g, "$1")
                                    color: entryWrap.modelData.enabled
                                        ? (itemArea.containsMouse ? trayMenuLoader.shell.colPrimary : trayMenuLoader.shell.colText)
                                        : Qt.rgba(trayMenuLoader.shell.colMuted.r, trayMenuLoader.shell.colMuted.g, trayMenuLoader.shell.colMuted.b, 0.50)
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                // Submenu arrow
                                Text {
                                    visible: !!entryWrap.modelData.hasChildren
                                    text: "›"
                                    color: trayMenuLoader.shell.colMuted
                                    font.pixelSize: 16
                                }
                            }

                            MouseArea {
                                id: itemArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !!entryWrap.modelData.enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    const entry = entryWrap.modelData
                                    if (!entry || !entry.enabled)
                                        return
                                    if (entry.hasChildren) {
                                        const next = trayMenuWin.menuStack.slice()
                                        next.push({ handle: entry, title: (entry.text || "").replace(/&([^&])/g, "$1") })
                                        trayMenuWin.menuStack = next
                                    } else {
                                        entry.triggered()
                                        trayMenuLoader.shell.closePopups()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
