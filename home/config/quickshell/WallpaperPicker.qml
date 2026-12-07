import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: pickerLoader
    required property var shell

    active: shell.pickerOpen

    PanelWindow {
        id: overlay

        screen: pickerLoader.shell.focusedScreen()

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: Qt.rgba(0, 0, 0, 0.48)
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-picker"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        MouseArea {
            anchors.fill: parent
            onClicked: pickerLoader.shell.pickerOpen = false
        }

        Rectangle {
            id: panel

            width: Math.min(overlay.width - 80, 940)
            height: Math.min(overlay.height - 80, 640)
            anchors.centerIn: parent

            radius: 16
            color: pickerLoader.shell.colSurface
            border.color: pickerLoader.shell.colPrimary
            border.width: 2

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: "Wallpapers"
                        color: pickerLoader.shell.colText
                        font.family: "Inter"
                        font.pixelSize: 18
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "← ↑ ↓ →  •  Enter  •  Esc"
                        color: pickerLoader.shell.colMuted
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        visible: pickerLoader.shell.wallpapers.length === 0
                        text: "No wallpapers found in ~/Pictures/Wallpapers or ~/.config/wallpapers"
                        color: pickerLoader.shell.colMuted
                        font.family: "Inter"
                        font.pixelSize: 14
                    }

                    GridView {
                        id: grid

                        anchors.fill: parent
                        clip: true
                        focus: true

                        property int columns: Math.max(1, Math.floor(width / 280))
                        cellWidth: Math.floor(width / columns)
                        cellHeight: Math.round(cellWidth * 0.66)

                        model: pickerLoader.shell.wallpapers

                        function selectActive() {
                            const activeIdx = pickerLoader.shell.wallpapers.findIndex(w => w.current)
                            if (activeIdx >= 0)
                                currentIndex = activeIdx
                        }

                        Component.onCompleted: {
                            selectActive()
                            forceActiveFocus()
                        }

                        onModelChanged: selectActive()

                        Keys.onEscapePressed: pickerLoader.shell.pickerOpen = false
                        Keys.onReturnPressed: {
                            if (currentIndex >= 0 && currentIndex < pickerLoader.shell.wallpapers.length)
                                pickerLoader.shell.applyWallpaper(pickerLoader.shell.wallpapers[currentIndex].path)
                        }
                        Keys.onEnterPressed: {
                            if (currentIndex >= 0 && currentIndex < pickerLoader.shell.wallpapers.length)
                                pickerLoader.shell.applyWallpaper(pickerLoader.shell.wallpapers[currentIndex].path)
                        }
                        Keys.onLeftPressed: moveCurrentIndexLeft()
                        Keys.onRightPressed: moveCurrentIndexRight()
                        Keys.onUpPressed: moveCurrentIndexUp()
                        Keys.onDownPressed: moveCurrentIndexDown()

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                        }

                        delegate: Item {
                            required property var modelData
                            required property int index

                            width: grid.cellWidth
                            height: grid.cellHeight

                            readonly property bool isSelected: grid.currentIndex === index

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 7
                                radius: 12
                                color: isSelected ? pickerLoader.shell.colContainerHigh : pickerLoader.shell.colContainer
                                border.color: isSelected ? pickerLoader.shell.colPrimary : pickerLoader.shell.colOutline
                                border.width: isSelected ? 2 : 1

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 6

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 6
                                        color: pickerLoader.shell.colSurface
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            source: "file://" + modelData.path
                                            sourceSize.width: 520
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth: true
                                        }

                                        Rectangle {
                                            visible: !!modelData.current
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            radius: 6
                                            color: pickerLoader.shell.colPrimary
                                            implicitWidth: activeLabel.implicitWidth + 12
                                            implicitHeight: activeLabel.implicitHeight + 4

                                            Text {
                                                id: activeLabel
                                                anchors.centerIn: parent
                                                text: "Active"
                                                color: pickerLoader.shell.colOnPrimary
                                                font.family: "Inter"
                                                font.pixelSize: 11
                                                font.bold: true
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        color: isSelected ? pickerLoader.shell.colPrimary : pickerLoader.shell.colText
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: grid.currentIndex = index
                                    onClicked: pickerLoader.shell.applyWallpaper(modelData.path)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
