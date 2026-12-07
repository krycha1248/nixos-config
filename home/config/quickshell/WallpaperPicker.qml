import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: pickerLoader
    required property var shell

    active: shell.activePopup === "wallpaper"

    PanelWindow {
        id: pickerWin

        screen: pickerLoader.shell.activePopupScreen || pickerLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        implicitWidth: Math.min(962, screen ? screen.width - 64 : 962)
        implicitHeight: Math.min(582, screen ? screen.height - 96 : 582)

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 16
            color: pickerLoader.shell.colGlass

            HyprBorder {
                shell: pickerLoader.shell
                radius: 16
            }

            Text {
                anchors.centerIn: parent
                visible: pickerLoader.shell.wallpapers.length === 0
                text: "No wallpapers found"
                color: pickerLoader.shell.colMuted
                font.family: "Inter"
                font.pixelSize: 17
            }

            GridView {
                id: grid

                anchors.fill: parent
                anchors.margins: 12
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds

                property int columns: Math.max(1, Math.floor(width / 290))
                cellWidth: Math.floor(width / columns)
                cellHeight: Math.round(cellWidth * 0.60)

                model: pickerLoader.shell.wallpapers

                function selectActive() {
                    const activeIdx = pickerLoader.shell.wallpapers.findIndex(w => w.current)
                    if (activeIdx >= 0) {
                        currentIndex = activeIdx
                        positionViewAtIndex(activeIdx, GridView.Contain)
                    }
                }

                Component.onCompleted: {
                    selectActive()
                    forceActiveFocus()
                }

                onModelChanged: selectActive()

                Keys.onEscapePressed: pickerLoader.shell.closePopups()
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
                    id: wpCell
                    required property var modelData
                    required property int index

                    width: grid.cellWidth
                    height: grid.cellHeight

                    readonly property bool isSelected: grid.currentIndex === index

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 5
                        radius: 10
                        color: pickerLoader.shell.colSurface

                        HyprBorder {
                            visible: wpCell.isSelected
                            shell: pickerLoader.shell
                            radius: 10
                        }

                        Item {
                            anchors.fill: parent
                            anchors.margins: 2

                            Rectangle {
                                id: thumbMask
                                anchors.fill: parent
                                radius: 8
                                layer.enabled: true
                                visible: false
                            }

                            Image {
                                anchors.fill: parent
                                source: "file://" + wpCell.modelData.path
                                sourceSize.width: 500
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: thumbMask
                                }
                            }

                            // Subtle active wallpaper indicator dot
                            Rectangle {
                                visible: !!wpCell.modelData.current
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 8
                                width: 12
                                height: 12
                                radius: 6
                                color: pickerLoader.shell.colPrimary
                                border.color: pickerLoader.shell.colOnPrimary
                                border.width: 1
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: {
                                if (grid.currentIndex !== wpCell.index)
                                    grid.currentIndex = wpCell.index
                            }
                            onClicked: pickerLoader.shell.applyWallpaper(wpCell.modelData.path)
                        }
                    }
                }
            }
        }
    }
}
