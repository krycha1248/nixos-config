import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

LazyLoader {
    id: clipLoader
    required property var shell

    active: shell.activePopup === "clipboard"

    PanelWindow {
        id: clipWin

        screen: clipLoader.shell.activePopupScreen || clipLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        property string query: ""
        property var rawItems: []
        property bool loading: true
        property var readyThumbs: ({})
        property int thumbVersion: 0

        readonly property string thumbDir: {
            const rt = Quickshell.env("XDG_RUNTIME_DIR")
            return (rt && rt.length > 0)
                ? (rt + "/qs-clip-thumbs")
                : ("/tmp/qs-clip-thumbs-" + (Quickshell.env("USER") || "user"))
        }

        readonly property var filteredItems: {
            const q = query.trim().toLowerCase()
            if (q.length === 0)
                return rawItems
            const out = []
            for (let i = 0; i < rawItems.length; i++) {
                const it = rawItems[i]
                if (it.preview.toLowerCase().indexOf(q) !== -1)
                    out.push(it)
            }
            return out
        }

        Process {
            id: listProc
            command: ["cliphist", "list"]
            property var buffer: []

            stdout: SplitParser {
                onRead: line => {
                    if (!line || line.length === 0)
                        return
                    const tab = line.indexOf("\t")
                    if (tab <= 0)
                        return
                    const id = line.slice(0, tab)
                    const preview = line.slice(tab + 1)
                    const isImage = preview.indexOf("[[ binary data ") === 0
                    listProc.buffer.push({
                        id: id,
                        raw: line,
                        preview: preview,
                        isImage: isImage
                    })
                }
            }

            onExited: {
                clipWin.rawItems = listProc.buffer
                clipWin.loading = false

                const allImgIds = []
                const imgIds = []
                for (let i = 0; i < clipWin.rawItems.length; i++) {
                    if (clipWin.rawItems[i].isImage) {
                        allImgIds.push(clipWin.rawItems[i].id)
                        if (imgIds.length < 24)
                            imgIds.push(clipWin.rawItems[i].id)
                    }
                }
                thumbProc.command = [
                    "sh",
                    "-c",
                    "dir=\"$1\"; keep=\"$2\"; shift 2; mkdir -p \"$dir\"; " +
                    "for f in \"$dir\"/*; do [ -e \"$f\" ] || continue; id=$(basename \"$f\"); " +
                    "case \" $keep \" in *\" $id \"*) ;; *) rm -f \"$f\" ;; esac; done; " +
                    "for id in \"$@\"; do f=\"$dir/$id\"; if [ ! -s \"$f\" ]; then cliphist decode \"$id\" > \"$f.tmp\" 2>/dev/null && mv \"$f.tmp\" \"$f\" || rm -f \"$f.tmp\"; fi; [ -s \"$f\" ] && echo \"$id\"; done",
                    "--",
                    clipWin.thumbDir,
                    allImgIds.join(" ")
                ].concat(imgIds)
                thumbProc.running = true
            }
        }

        Process {
            id: thumbProc
            stdout: SplitParser {
                onRead: id => {
                    const clean = id.trim()
                    if (clean.length > 0) {
                        const next = Object.assign({}, clipWin.readyThumbs)
                        next[clean] = true
                        clipWin.readyThumbs = next
                        clipWin.thumbVersion += 1
                    }
                }
            }
        }

        Component.onCompleted: {
            listProc.buffer = []
            listProc.running = true
        }

        function selectEntry(item) {
            if (!item)
                return
            clipLoader.shell.closePopups()
            Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "--", item.id])
        }

        function selectCurrent() {
            const list = filteredItems
            if (list.length === 0)
                return
            const idx = Math.max(0, Math.min(clipList.currentIndex, list.length - 1))
            selectEntry(list[idx])
        }

        function deleteEntry(item) {
            if (!item)
                return
            const prevIdx = clipList.currentIndex
            Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete; rm -f \"$2/$3\"", "--", item.raw, thumbDir, item.id])
            const next = []
            for (let i = 0; i < rawItems.length; i++) {
                if (rawItems[i].id !== item.id)
                    next.push(rawItems[i])
            }
            rawItems = next
            const remaining = filteredItems.length
            if (remaining > 0) {
                const targetIdx = Math.max(0, Math.min(prevIdx, remaining - 1))
                clipList.currentIndex = targetIdx
                clipList.positionViewAtIndex(targetIdx, ListView.Contain)
            }
        }

        function deleteCurrent() {
            const list = filteredItems
            if (list.length === 0)
                return
            const idx = Math.max(0, Math.min(clipList.currentIndex, list.length - 1))
            deleteEntry(list[idx])
        }

        function clearAll() {
            if (thumbProc.running)
                thumbProc.running = false
            Quickshell.execDetached(["sh", "-c", "cliphist wipe; rm -rf \"$1\"", "--", thumbDir])
            rawItems = []
            readyThumbs = ({})
        }

        function moveSelection(delta) {
            const count = filteredItems.length
            if (count <= 0)
                return
            clipList.lockKeyboard()
            let next = clipList.currentIndex + delta
            if (next < 0)
                next = count - 1
            else if (next >= count)
                next = 0
            clipList.currentIndex = next
            clipList.positionViewAtIndex(next, ListView.Contain)
        }

        implicitWidth: Math.min(602, screen ? screen.width - 48 : 602)
        implicitHeight: 442

        Rectangle {
            id: clipCard
            anchors.fill: parent
            anchors.margins: 1
            radius: clipLoader.shell.radiusModal
            color: clipLoader.shell.colGlass

            HyprBorder {
                shell: clipLoader.shell
                radius: clipLoader.shell.radiusModal
            }

            PointerHoverGuard {
                id: clipHover
                indexAtPoint: (x, y) => clipList.indexUnder(x, y)
                onHoveredIndex: idx => {
                    if (clipList.currentIndex !== idx)
                        clipList.currentIndex = idx
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Search bar + Clear all button
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: "󰅌"
                            color: clipLoader.shell.colPrimary
                            font.family: clipLoader.shell.fontMono
                            font.pixelSize: 20
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: searchInput.text.length === 0
                                text: "Search clipboard..."
                                color: clipLoader.shell.colMuted
                                font.family: clipLoader.shell.fontSans
                                font.pixelSize: 19
                            }

                            TextInput {
                                id: searchInput
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                color: clipLoader.shell.colText
                                selectionColor: clipLoader.shell.colPrimary
                                selectedTextColor: clipLoader.shell.colOnPrimary
                                font.family: clipLoader.shell.fontSans
                                font.pixelSize: 19
                                clip: true
                                focus: true

                                Component.onCompleted: forceActiveFocus()

                                onTextChanged: {
                                    clipWin.query = text
                                    clipList.lockKeyboard()
                                    clipList.currentIndex = 0
                                    clipList.positionViewAtBeginning()
                                }

                                Keys.onEscapePressed: clipLoader.shell.closePopups()
                                Keys.onReturnPressed: clipWin.selectCurrent()
                                Keys.onEnterPressed: clipWin.selectCurrent()
                                Keys.onUpPressed: clipWin.moveSelection(-1)
                                Keys.onDownPressed: clipWin.moveSelection(1)
                                Keys.onTabPressed: event => {
                                    clipWin.moveSelection(1)
                                    event.accepted = true
                                }
                                Keys.onBacktabPressed: event => {
                                    clipWin.moveSelection(-1)
                                    event.accepted = true
                                }
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Delete) {
                                        clipWin.deleteCurrent()
                                        event.accepted = true
                                    } else if (event.modifiers & Qt.ControlModifier) {
                                        if (event.key === Qt.Key_N || event.key === Qt.Key_J) {
                                            clipWin.moveSelection(1)
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_P || event.key === Qt.Key_K) {
                                            clipWin.moveSelection(-1)
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_U) {
                                            searchInput.text = ""
                                            event.accepted = true
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            visible: clipWin.rawItems.length > 0
                            height: 28
                            implicitWidth: clearTxt.implicitWidth + 16
                            radius: 8
                            color: clearArea.containsMouse ? clipLoader.shell.colError : clipLoader.shell.colGlassSubtle

                            Text {
                                id: clearTxt
                                anchors.centerIn: parent
                                text: "Clear"
                                color: clearArea.containsMouse ? clipLoader.shell.colOnPrimary : clipLoader.shell.colText
                                font.family: clipLoader.shell.fontSans
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: clearArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: clipWin.clearAll()
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(clipLoader.shell.colOutline.r, clipLoader.shell.colOutline.g, clipLoader.shell.colOutline.b, 0.45)
                }

                // Clipboard list
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 6

                    Text {
                        visible: !clipWin.loading && clipWin.filteredItems.length === 0
                        anchors.centerIn: parent
                        text: clipWin.query.trim().length > 0 ? "No matching entries" : "Clipboard history is empty"
                        color: clipLoader.shell.colMuted
                        font.family: clipLoader.shell.fontSans
                        font.pixelSize: 16
                    }

                    ListView {
                        id: clipList
                        visible: clipWin.filteredItems.length > 0
                        anchors.fill: parent
                        clip: true
                        spacing: 1
                        currentIndex: 0
                        boundsBehavior: Flickable.StopAtBounds
                        model: clipWin.filteredItems

                        function indexUnder(rootX, rootY) {
                            if (rootX < 0 || rootY < 0)
                                return -1
                            const local = mapFromItem(clipCard, rootX, rootY)
                            if (local.x < 0 || local.y < 0 || local.x >= width || local.y >= height)
                                return -1
                            return indexAt(local.x + contentX, local.y + contentY)
                        }

                        function lockKeyboard() {
                            clipHover.lockKeyboard()
                        }

                        onContentYChanged: clipHover.updateParked()

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                        }

                        delegate: Rectangle {
                            id: clipRow
                            required property var modelData
                            required property int index

                            readonly property bool isCurrent: clipList.currentIndex === index
                            readonly property bool thumbReady: !!(clipRow.modelData.isImage && clipWin.thumbVersion >= 0 && clipWin.readyThumbs[clipRow.modelData.id])

                            width: clipList.width
                            height: clipRow.modelData.isImage ? 68 : 40
                            radius: 8
                            color: isCurrent
                                ? Qt.rgba(clipLoader.shell.colPrimary.r, clipLoader.shell.colPrimary.g, clipLoader.shell.colPrimary.b, 0.20)
                                : "transparent"

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: false
                                cursorShape: Qt.PointingHandCursor
                                onClicked: clipWin.selectEntry(clipRow.modelData)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    visible: clipRow.modelData.isImage
                                    Layout.preferredWidth: 76
                                    Layout.preferredHeight: 52
                                    radius: 6
                                    color: clipLoader.shell.colGlassSubtle
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        source: clipRow.thumbReady ? ("file://" + clipWin.thumbDir + "/" + clipRow.modelData.id) : ""
                                        sourceSize.width: 152
                                        sourceSize.height: 104
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                    }

                                    Text {
                                        visible: !clipRow.thumbReady
                                        anchors.centerIn: parent
                                        text: "󰋩"
                                        color: clipLoader.shell.colMuted
                                        font.family: clipLoader.shell.fontMono
                                        font.pixelSize: 18
                                    }
                                }

                                Text {
                                    visible: !clipRow.modelData.isImage
                                    text: "󰈙"
                                    color: clipRow.isCurrent ? clipLoader.shell.colPrimary : clipLoader.shell.colMuted
                                    font.family: clipLoader.shell.fontMono
                                    font.pixelSize: 16
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: clipRow.modelData.preview || ""
                                    color: clipRow.isCurrent ? clipLoader.shell.colPrimary : clipLoader.shell.colText
                                    font.family: clipLoader.shell.fontSans
                                    font.pixelSize: clipRow.modelData.isImage ? 13 : 15
                                    font.weight: clipRow.isCurrent ? Font.Medium : Font.Normal
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    textFormat: Text.PlainText
                                }

                                Rectangle {
                                    width: 24
                                    height: 24
                                    radius: 6
                                    color: delArea.containsMouse ? clipLoader.shell.colContainerHigh : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: delArea.containsMouse ? clipLoader.shell.colError : clipLoader.shell.colMuted
                                        font.pixelSize: 16
                                    }
                                    MouseArea {
                                        id: delArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: clipWin.deleteEntry(clipRow.modelData)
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
