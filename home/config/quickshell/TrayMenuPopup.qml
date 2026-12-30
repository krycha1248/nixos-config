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

        onCurrentMenuChanged: {
            if (menuFlick)
                menuFlick.contentY = 0
        }

        function cleanLabel(s) {
            return String(s || "")
                .replace(/&&/g, "\u0001")
                .replace(/&([^\s])/g, "$1")
                .replace(/\u0001/g, "&")
        }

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
            top: 10
            right: Math.max(8, trayMenuLoader.shell.trayMenuRightMargin)
        }

        implicitWidth: 224
        implicitHeight: Math.min(Math.max(40, menuCol.implicitHeight + 16), screen ? screen.height - 64 : 600)
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: trayMenuLoader.shell.radiusPanel
            color: trayMenuLoader.shell.colGlass

            HyprBorder {
                shell: trayMenuLoader.shell
                radius: trayMenuLoader.shell.radiusPanel
            }

            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onEscapePressed: {
                if (trayMenuWin.menuStack.length > 0) {
                    const next = trayMenuWin.menuStack.slice(0, -1)
                    trayMenuWin.menuStack = next
                } else {
                    trayMenuLoader.shell.closePopups()
                }
            }

            Flickable {
                id: menuFlick
                anchors.fill: parent
                anchors.margins: 6
                contentWidth: width
                contentHeight: menuCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: menuCol
                    width: parent.width
                    spacing: 2

                // Back button when inside a submenu
                Rectangle {
                    visible: trayMenuWin.menuStack.length > 0
                    Layout.fillWidth: true
                    height: 30
                    radius: 6
                    color: backArea.containsMouse
                        ? Qt.rgba(trayMenuLoader.shell.colText.r, trayMenuLoader.shell.colText.g, trayMenuLoader.shell.colText.b, 0.10)
                        : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            text: "‹"
                            color: trayMenuLoader.shell.colText
                            font.pixelSize: 15
                            font.bold: true
                        }

                        Text {
                            Layout.fillWidth: true
                            text: trayMenuWin.menuStack.length > 0 ? trayMenuWin.menuStack[trayMenuWin.menuStack.length - 1].title : "Back"
                            color: trayMenuLoader.shell.colText
                            font.family: trayMenuLoader.shell.fontSans
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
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
                    color: Qt.rgba(trayMenuLoader.shell.colText.r, trayMenuLoader.shell.colText.g, trayMenuLoader.shell.colText.b, 0.12)
                }

                Text {
                    visible: !menuOpener.children || menuOpener.children.values.length === 0
                    Layout.fillWidth: true
                    Layout.margins: 6
                    horizontalAlignment: Text.AlignHCenter
                    text: "Loading menu..."
                    color: trayMenuLoader.shell.colMuted
                    font.family: trayMenuLoader.shell.fontSans
                    font.pixelSize: 13
                }

                Repeater {
                    model: menuOpener.children ? menuOpener.children.values : []

                    delegate: Item {
                        id: entryWrap
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: modelData.isSeparator ? 9 : 30

                        // Separator line
                        Rectangle {
                            visible: entryWrap.modelData.isSeparator
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            height: 1
                            color: Qt.rgba(trayMenuLoader.shell.colText.r, trayMenuLoader.shell.colText.g, trayMenuLoader.shell.colText.b, 0.12)
                        }

                        // Clickable entry
                        Rectangle {
                            visible: !entryWrap.modelData.isSeparator
                            anchors.fill: parent
                            radius: 6
                            color: (entryWrap.modelData.enabled && itemArea.containsMouse)
                                ? Qt.rgba(trayMenuLoader.shell.colText.r, trayMenuLoader.shell.colText.g, trayMenuLoader.shell.colText.b, 0.10)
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
                                    font.family: trayMenuLoader.shell.fontMono
                                    font.pixelSize: 13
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
                                    text: trayMenuWin.cleanLabel(entryWrap.modelData.text)
                                    color: entryWrap.modelData.enabled
                                        ? trayMenuLoader.shell.colText
                                        : Qt.rgba(trayMenuLoader.shell.colMuted.r, trayMenuLoader.shell.colMuted.g, trayMenuLoader.shell.colMuted.b, 0.50)
                                    font.family: trayMenuLoader.shell.fontSans
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                // Submenu arrow
                                Text {
                                    visible: !!entryWrap.modelData.hasChildren
                                    text: "›"
                                    color: trayMenuLoader.shell.colMuted
                                    font.pixelSize: 15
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
                                        next.push({ handle: entry, title: trayMenuWin.cleanLabel(entry.text) })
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
}
