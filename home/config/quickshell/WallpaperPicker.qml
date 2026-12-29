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
            id: wpCard
            anchors.fill: parent
            anchors.margins: 1
            radius: pickerLoader.shell.radiusModal
            color: pickerLoader.shell.colGlass

            HyprBorder {
                shell: pickerLoader.shell
                radius: pickerLoader.shell.radiusModal
            }

            Timer {
                id: wpOpenSettle
                interval: 80
                running: true
            }

            // Window-level HoverHandler never fires from GridView scrolling
            HoverHandler {
                id: wpHover
                onPointChanged: {
                    const p = point.position
                    if (grid.lastMouseX < 0) {
                        grid.lastMouseX = p.x
                        grid.lastMouseY = p.y
                        if (wpOpenSettle.running) {
                            grid.parkedIndex = grid.indexUnder(p.x, p.y)
                            return
                        }
                    } else {
                        if (Math.abs(p.x - grid.lastMouseX) < 2 && Math.abs(p.y - grid.lastMouseY) < 2)
                            return
                        grid.lastMouseX = p.x
                        grid.lastMouseY = p.y
                    }
                    const idx = grid.indexUnder(p.x, p.y)
                    if (idx < 0)
                        return
                    if (grid.keyboardMode) {
                        if (idx === grid.parkedIndex)
                            return
                        grid.keyboardMode = false
                    }
                    grid.userNavigated = true
                    if (grid.currentIndex !== idx)
                        grid.currentIndex = idx
                }
            }

            Text {
                anchors.centerIn: parent
                visible: pickerLoader.shell.wallpapers.length === 0
                text: "No wallpapers found"
                color: pickerLoader.shell.colMuted
                font.family: pickerLoader.shell.fontSans
                font.pixelSize: 17
            }

            GridView {
                id: grid

                anchors.fill: parent
                anchors.margins: 8
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds

                property int columns: Math.max(1, Math.floor(width / 290))
                property real lastMouseX: -1
                property real lastMouseY: -1
                property int parkedIndex: -1
                property bool keyboardMode: true
                property bool userNavigated: false
                cellWidth: Math.floor(width / columns)
                cellHeight: Math.round(cellWidth * 0.60)

                model: pickerLoader.shell.wallpapers

                function indexUnder(rootX, rootY) {
                    if (rootX < 0 || rootY < 0)
                        return -1
                    const local = mapFromItem(wpCard, rootX, rootY)
                    if (local.x < 0 || local.y < 0 || local.x >= width || local.y >= height)
                        return -1
                    return indexAt(local.x + contentX, local.y + contentY)
                }

                function lockKeyboard() {
                    userNavigated = true
                    keyboardMode = true
                    parkedIndex = indexUnder(lastMouseX, lastMouseY)
                }

                onContentYChanged: {
                    if (keyboardMode && lastMouseX >= 0)
                        parkedIndex = indexUnder(lastMouseX, lastMouseY)
                }

                function selectActive() {
                    if (userNavigated)
                        return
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
                Keys.onLeftPressed: { lockKeyboard(); moveCurrentIndexLeft() }
                Keys.onRightPressed: { lockKeyboard(); moveCurrentIndexRight() }
                Keys.onUpPressed: { lockKeyboard(); moveCurrentIndexUp() }
                Keys.onDownPressed: { lockKeyboard(); moveCurrentIndexDown() }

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
                        anchors.margins: 3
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
                                anchors.margins: 7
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
                            hoverEnabled: false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pickerLoader.shell.applyWallpaper(wpCell.modelData.path)
                        }
                    }
                }
            }
        }
    }
}
