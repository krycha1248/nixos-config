import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

LazyLoader {
    id: winLoader
    required property var shell

    active: shell.activePopup === "windows"

    PanelWindow {
        id: winPopup

        screen: winLoader.shell.activePopupScreen || winLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        property string query: ""

        readonly property var filteredWindows: {
            const q = query.trim().toLowerCase()
            const list = Hyprland.toplevels.values
            const out = []

            for (let i = 0; i < list.length; i++) {
                const top = list[i]
                if (!top || !top.address)
                    continue
                const ipc = top.lastIpcObject || ({})
                const title = String(top.title || ipc.title || "").trim()
                const appId = (top.wayland && top.wayland.appId)
                    ? String(top.wayland.appId)
                    : String(ipc["class"] || ipc.initialClass || "")
                const ws = top.workspace
                const wsId = ws ? ws.id : (ipc.workspace ? ipc.workspace.id : 0)
                const wsName = ws ? String(ws.name || ws.id) : (ipc.workspace ? String(ipc.workspace.name || ipc.workspace.id) : "?")
                const hist = (ipc.focusHistoryID !== undefined) ? Number(ipc.focusHistoryID) : 99999

                if (q.length > 0) {
                    const hay = (title + " " + appId + " " + wsName + " ws" + wsId).toLowerCase()
                    if (hay.indexOf(q) === -1)
                        continue
                }

                out.push({
                    toplevel: top,
                    workspace: ws,
                    title: title || appId || "Window",
                    appId: appId,
                    wsLabel: wsId < 0 ? "Special" : ("WS " + wsName),
                    hist: hist,
                    active: !!top.activated
                })
            }

            out.sort((a, b) => {
                if (a.hist !== b.hist)
                    return a.hist - b.hist
                return a.title.localeCompare(b.title)
            })

            return out
        }

        function activateEntry(item) {
            if (!item)
                return
            winLoader.shell.closePopups()
            winLoader.shell.focusWindowOnWorkspace(item.workspace, item.toplevel)
        }

        function activateCurrent() {
            const list = filteredWindows
            if (list.length === 0)
                return
            const idx = Math.max(0, Math.min(winList.currentIndex, list.length - 1))
            activateEntry(list[idx])
        }

        function moveSelection(delta) {
            const count = filteredWindows.length
            if (count <= 0)
                return
            winList.lockKeyboard()
            let next = winList.currentIndex + delta
            if (next < 0)
                next = count - 1
            else if (next >= count)
                next = 0
            winList.currentIndex = next
            winList.positionViewAtIndex(next, ListView.Contain)
        }

        Component.onCompleted: {
            Hyprland.refreshToplevels()
            if (filteredWindows.length >= 2)
                winList.currentIndex = 1
        }

        implicitWidth: Math.min(642, screen ? screen.width - 48 : 642)
        implicitHeight: 442

        Rectangle {
            id: winCard
            anchors.fill: parent
            anchors.margins: 1
            radius: winLoader.shell.radiusModal
            color: winLoader.shell.colGlass

            HyprBorder {
                shell: winLoader.shell
                radius: winLoader.shell.radiusModal
            }

            Timer {
                id: openSettle
                interval: 80
                running: true
            }

            HoverHandler {
                onPointChanged: {
                    const p = point.position
                    if (winList.lastMouseX < 0) {
                        winList.lastMouseX = p.x
                        winList.lastMouseY = p.y
                        if (openSettle.running) {
                            winList.parkedIndex = winList.indexUnder(p.x, p.y)
                            return
                        }
                    } else {
                        if (Math.abs(p.x - winList.lastMouseX) < 2 && Math.abs(p.y - winList.lastMouseY) < 2)
                            return
                        winList.lastMouseX = p.x
                        winList.lastMouseY = p.y
                    }
                    const idx = winList.indexUnder(p.x, p.y)
                    if (idx < 0)
                        return
                    if (winList.keyboardMode) {
                        if (idx === winList.parkedIndex)
                            return
                        winList.keyboardMode = false
                    }
                    if (winList.currentIndex !== idx)
                        winList.currentIndex = idx
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Search bar
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: "󱂬"
                            color: winLoader.shell.colPrimary
                            font.family: winLoader.shell.fontMono
                            font.pixelSize: 20
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: searchInput.text.length === 0
                                text: "Switch window..."
                                color: winLoader.shell.colMuted
                                font.family: winLoader.shell.fontSans
                                font.pixelSize: 19
                            }

                            TextInput {
                                id: searchInput
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                color: winLoader.shell.colText
                                selectionColor: winLoader.shell.colPrimary
                                selectedTextColor: winLoader.shell.colOnPrimary
                                font.family: winLoader.shell.fontSans
                                font.pixelSize: 19
                                clip: true
                                focus: true

                                Component.onCompleted: forceActiveFocus()

                                onTextChanged: {
                                    winPopup.query = text
                                    winList.lockKeyboard()
                                    winList.currentIndex = 0
                                    winList.positionViewAtBeginning()
                                }

                                Keys.onEscapePressed: winLoader.shell.closePopups()
                                Keys.onReturnPressed: winPopup.activateCurrent()
                                Keys.onEnterPressed: winPopup.activateCurrent()
                                Keys.onUpPressed: winPopup.moveSelection(-1)
                                Keys.onDownPressed: winPopup.moveSelection(1)
                                Keys.onTabPressed: event => {
                                    winPopup.moveSelection(1)
                                    event.accepted = true
                                }
                                Keys.onBacktabPressed: event => {
                                    winPopup.moveSelection(-1)
                                    event.accepted = true
                                }
                                Keys.onPressed: event => {
                                    if (event.modifiers & Qt.ControlModifier) {
                                        if (event.key === Qt.Key_N || event.key === Qt.Key_J) {
                                            winPopup.moveSelection(1)
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_P || event.key === Qt.Key_K) {
                                            winPopup.moveSelection(-1)
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_U) {
                                            searchInput.text = ""
                                            event.accepted = true
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(winLoader.shell.colOutline.r, winLoader.shell.colOutline.g, winLoader.shell.colOutline.b, 0.45)
                }

                // Window list
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 6

                    Text {
                        visible: winPopup.filteredWindows.length === 0
                        anchors.centerIn: parent
                        text: "No open windows"
                        color: winLoader.shell.colMuted
                        font.family: winLoader.shell.fontSans
                        font.pixelSize: 16
                    }

                    ListView {
                        id: winList
                        visible: winPopup.filteredWindows.length > 0
                        anchors.fill: parent
                        clip: true
                        spacing: 2
                        currentIndex: 0
                        property real lastMouseX: -1
                        property real lastMouseY: -1
                        property int parkedIndex: -1
                        property bool keyboardMode: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: winPopup.filteredWindows

                        function indexUnder(rootX, rootY) {
                            if (rootX < 0 || rootY < 0)
                                return -1
                            const local = mapFromItem(winCard, rootX, rootY)
                            if (local.x < 0 || local.y < 0 || local.x >= width || local.y >= height)
                                return -1
                            return indexAt(local.x + contentX, local.y + contentY)
                        }

                        function lockKeyboard() {
                            keyboardMode = true
                            parkedIndex = indexUnder(lastMouseX, lastMouseY)
                        }

                        onContentYChanged: {
                            if (keyboardMode && lastMouseX >= 0)
                                parkedIndex = indexUnder(lastMouseX, lastMouseY)
                        }

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                        }

                        delegate: Rectangle {
                            id: winRow
                            required property var modelData
                            required property int index

                            readonly property bool isCurrent: winList.currentIndex === index

                            width: winList.width
                            height: 46
                            radius: 8
                            color: isCurrent
                                ? Qt.rgba(winLoader.shell.colPrimary.r, winLoader.shell.colPrimary.g, winLoader.shell.colPrimary.b, 0.20)
                                : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Image {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    source: winLoader.shell.resolveAppIcon(winRow.modelData.appId)
                                    sourceSize.width: 32
                                    sourceSize.height: 32
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: winRow.modelData.title
                                        color: winRow.isCurrent ? winLoader.shell.colPrimary : winLoader.shell.colText
                                        font.family: winLoader.shell.fontSans
                                        font.pixelSize: 15
                                        font.weight: winRow.isCurrent ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        visible: winRow.modelData.appId.length > 0
                                        Layout.fillWidth: true
                                        text: winRow.modelData.appId
                                        color: winLoader.shell.colMuted
                                        font.family: winLoader.shell.fontSans
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }
                                }

                                Rectangle {
                                    height: 24
                                    implicitWidth: wsLbl.implicitWidth + 12
                                    radius: 6
                                    color: winLoader.shell.colGlassSubtle
                                    Text {
                                        id: wsLbl
                                        anchors.centerIn: parent
                                        text: winRow.modelData.wsLabel
                                        color: winRow.isCurrent ? winLoader.shell.colPrimary : winLoader.shell.colMuted
                                        font.family: winLoader.shell.fontMono
                                        font.pixelSize: 11
                                        font.bold: winRow.isCurrent
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: false
                                cursorShape: Qt.PointingHandCursor
                                onClicked: winPopup.activateEntry(winRow.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
