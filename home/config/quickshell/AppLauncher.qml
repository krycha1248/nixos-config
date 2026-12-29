import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: launcherLoader
    required property var shell

    property var openCounts: ({})
    readonly property bool shouldBeOpen: shell.activePopup === "launcher"

    active: false

    onShouldBeOpenChanged: {
        if (shouldBeOpen)
            openCounts = Object.assign({}, shell.launcherCounts || ({}))
        active = shouldBeOpen
    }

    Component.onCompleted: {
        if (shouldBeOpen) {
            openCounts = Object.assign({}, shell.launcherCounts || ({}))
            active = true
        }
    }

    PanelWindow {
        id: launcherWin

        screen: launcherLoader.shell.activePopupScreen || launcherLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        property string query: ""

        readonly property string calcResult: {
            const raw = query.trim()
            if (raw.length === 0)
                return ""
            const explicit = raw.startsWith("=")
            const expr = (explicit ? raw.slice(1) : raw).trim()
            if (expr.length === 0)
                return ""
            if (!explicit) {
                if (!/^[0-9.(+\-]|^(sqrt|sin|cos|tan|abs|round|floor|ceil|log|ln|pow|pi|e)\b/i.test(expr))
                    return ""
                if (!/[+\-*/%^()]/.test(expr))
                    return ""
            }
            if (!/^[0-9a-zA-Z_+\-*/%^().,\s]+$/.test(expr))
                return ""
            const tokens = expr.match(/[a-zA-Z_]+/g) || []
            const allowed = {
                sqrt: "Math.sqrt",
                sin: "Math.sin",
                cos: "Math.cos",
                tan: "Math.tan",
                abs: "Math.abs",
                round: "Math.round",
                floor: "Math.floor",
                ceil: "Math.ceil",
                log: "Math.log10",
                ln: "Math.log",
                pow: "Math.pow",
                pi: "Math.PI",
                e: "Math.E"
            }
            for (let i = 0; i < tokens.length; i++) {
                if (!(tokens[i].toLowerCase() in allowed))
                    return ""
            }
            try {
                const jsExpr = expr
                    .replace(/\^/g, "**")
                    .replace(/[a-zA-Z_]+/g, m => allowed[m.toLowerCase()])
                const val = Function('"use strict"; return (' + jsExpr + ')')()
                if (typeof val !== "number" || !isFinite(val))
                    return ""
                const cleaned = Math.abs(val) < 1e15 ? Number(val.toPrecision(12)) : val
                const str = String(cleaned)
                if (!explicit && str === expr)
                    return ""
                return str
            } catch (e) {
                return ""
            }
        }

        function copyCalcResult() {
            if (!calcResult)
                return
            const res = calcResult
            launcherLoader.shell.closePopups()
            Quickshell.execDetached(["wl-copy", "--", res])
            Quickshell.execDetached(["notify-send", "-t", "2000", "-i", "accessories-calculator-symbolic", "Calculator", "Copied: " + res])
        }

        readonly property var filteredApps: {
            const q = query.trim().toLowerCase()
            const all = DesktopEntries.applications.values
            const counts = launcherLoader.openCounts
            const matches = []

            for (let i = 0; i < all.length; i++) {
                const app = all[i]
                if (!app || app.noDisplay || !app.name)
                    continue

                const name = String(app.name)
                const nameL = name.toLowerCase()
                const genericL = String(app.genericName || "").toLowerCase()
                const commentL = String(app.comment || "").toLowerCase()
                const idL = String(app.id || "").toLowerCase()
                const idBaseL = idL.endsWith(".desktop") ? idL.slice(0, -8) : idL
                let keywordsL = ""
                if (app.keywords && app.keywords.length > 0) {
                    const kw = []
                    for (let ki = 0; ki < app.keywords.length; ki++)
                        kw.push(String(app.keywords[ki]))
                    keywordsL = kw.join(" ").toLowerCase()
                }
                let catsL = ""
                if (app.categories && app.categories.length > 0) {
                    const ct = []
                    for (let ci = 0; ci < app.categories.length; ci++)
                        ct.push(String(app.categories[ci]))
                    catsL = ct.join(" ").toLowerCase()
                }

                let score = 0
                let exact = false
                let primary = true
                if (q.length === 0) {
                    score = 100
                } else if (nameL === q || (idBaseL.length > 0 && idBaseL === q)) {
                    score = 1000
                    exact = true
                } else if (nameL.startsWith(q)) {
                    score = 800
                } else if (nameL.indexOf(" " + q) !== -1 || nameL.indexOf("-" + q) !== -1) {
                    score = 650
                } else if (nameL.indexOf(q) !== -1) {
                    score = 500
                } else if (idBaseL.startsWith(q) || genericL.startsWith(q)) {
                    score = 400
                } else if (idBaseL.indexOf(q) !== -1 || genericL.indexOf(q) !== -1) {
                    score = 350
                } else {
                    let qi = 0
                    for (let ni = 0; ni < nameL.length && qi < q.length; ni++) {
                        if (nameL[ni] === q[qi])
                            qi++
                    }
                    if (qi === q.length) {
                        score = 200
                    } else if (keywordsL.indexOf(q) !== -1) {
                        score = 180
                        primary = false
                    } else if (commentL.indexOf(q) !== -1 || catsL.indexOf(q) !== -1) {
                        score = 150
                        primary = false
                    }
                }

                if (score > 0) {
                    const key = launcherLoader.shell.launcherCacheKey(app)
                    const count = Number(counts[key] || 0)
                    matches.push({ entry: app, exact: exact, primary: primary, count: count, score: score, nameL: nameL })
                }
            }

            matches.sort((a, b) => {
                if (a.exact !== b.exact)
                    return a.exact ? -1 : 1
                if (a.primary !== b.primary)
                    return a.primary ? -1 : 1
                if (b.count !== a.count)
                    return b.count - a.count
                if (b.score !== a.score)
                    return b.score - a.score
                return a.nameL.localeCompare(b.nameL)
            })

            return matches.map(m => m.entry)
        }

        function launchEntry(entry) {
            if (!entry)
                return
            launcherLoader.shell.recordLauncherUsage(launcherLoader.shell.launcherCacheKey(entry))

            // If the app is already running in the system tray (e.g. Bitwarden/Discord minimized to tray),
            // wake or focus it directly instead of spawning a second instance that exits silently.
            if (!entry.runInTerminal) {
                const trayItem = launcherLoader.shell.findTrayItemForApp(entry)
                if (trayItem) {
                    launcherLoader.shell.activateTrayItem(trayItem)
                    return
                }
            }

            launcherLoader.shell.closePopups()
            const hasCmd = !!(entry.command && entry.command.length > 0)
            const idStr = (entry.id && String(entry.id).length > 0) ? String(entry.id) : ""
            const validDesktopId = idStr.length > 0 && /^[A-Za-z0-9_.-]+$/.test(idStr)
            if (entry.runInTerminal && hasCmd) {
                const args = ["uwsm", "app", "--", "kitty"]
                if (entry.workingDirectory && String(entry.workingDirectory).length > 0) {
                    args.push("--directory")
                    args.push(String(entry.workingDirectory))
                }
                args.push("--")
                for (let i = 0; i < entry.command.length; i++)
                    args.push(String(entry.command[i]))
                Quickshell.execDetached(args)
            } else if (validDesktopId) {
                // Quickshell's DesktopEntry.id always strips the trailing ".desktop" extension,
                // so IDs whose own name ends in ".desktop" (e.g. org.telegram.desktop) still
                // need ".desktop" appended to match org.telegram.desktop.desktop.
                const desktopId = idStr + ".desktop"
                Quickshell.execDetached(["uwsm", "app", "--", desktopId])
            } else if (hasCmd) {
                const args = ["uwsm", "app"]
                if (entry.workingDirectory && String(entry.workingDirectory).length > 0) {
                    args.push("-p")
                    args.push("WorkingDirectory=" + String(entry.workingDirectory))
                }
                args.push("--")
                for (let i = 0; i < entry.command.length; i++)
                    args.push(String(entry.command[i]))
                Quickshell.execDetached(args)
            } else {
                entry.execute()
            }
        }

        function launchCurrent() {
            if (calcResult.length > 0 && (query.trim().startsWith("=") || filteredApps.length === 0)) {
                copyCalcResult()
                return
            }
            const list = filteredApps
            if (list.length > 0) {
                const idx = Math.max(0, Math.min(appList.currentIndex, list.length - 1))
                launchEntry(list[idx])
                return
            }
            const cmd = query.trim()
            if (cmd.length > 0) {
                launcherLoader.shell.closePopups()
                Quickshell.execDetached(["uwsm", "app", "--", "sh", "-c", cmd])
            }
        }

        function expungeCurrent() {
            const list = filteredApps
            if (list.length === 0)
                return
            const idx = Math.max(0, Math.min(appList.currentIndex, list.length - 1))
            const key = launcherLoader.shell.launcherCacheKey(list[idx])
            if (!key || !(key in launcherLoader.openCounts))
                return
            launcherLoader.shell.removeLauncherUsage(key)
            const next = Object.assign({}, launcherLoader.openCounts)
            delete next[key]
            launcherLoader.openCounts = next
        }

        function moveSelection(delta) {
            const count = filteredApps.length
            if (count <= 0)
                return
            appList.lockKeyboard()
            let next = appList.currentIndex + delta
            if (next < 0)
                next = count - 1
            else if (next >= count)
                next = 0
            appList.currentIndex = next
            appList.positionViewAtIndex(next, ListView.Contain)
        }

        // Fixed dimensions so the window never jumps or resizes while filtering
        implicitWidth: Math.min(602, screen ? screen.width - 48 : 602)
        implicitHeight: 442

        Rectangle {
            id: launcherCard
            anchors.fill: parent
            anchors.margins: 1
            radius: launcherLoader.shell.radiusModal
            color: launcherLoader.shell.colGlass

            HyprBorder {
                shell: launcherLoader.shell
                radius: launcherLoader.shell.radiusModal
            }

            Timer {
                id: appOpenSettle
                interval: 80
                running: true
            }

            // Window-level HoverHandler never fires from ListView scrolling
            HoverHandler {
                id: launcherHover
                onPointChanged: {
                    const p = point.position
                    if (appList.lastMouseX < 0) {
                        appList.lastMouseX = p.x
                        appList.lastMouseY = p.y
                        if (appOpenSettle.running) {
                            appList.parkedIndex = appList.indexUnder(p.x, p.y)
                            return
                        }
                    } else {
                        if (Math.abs(p.x - appList.lastMouseX) < 2 && Math.abs(p.y - appList.lastMouseY) < 2)
                            return
                        appList.lastMouseX = p.x
                        appList.lastMouseY = p.y
                    }
                    const idx = appList.indexUnder(p.x, p.y)
                    if (idx < 0)
                        return
                    if (appList.keyboardMode) {
                        if (idx === appList.parkedIndex)
                            return
                        appList.keyboardMode = false
                    }
                    if (appList.currentIndex !== idx)
                        appList.currentIndex = idx
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Search input
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: "󰍉"
                            color: launcherLoader.shell.colPrimary
                            font.family: launcherLoader.shell.fontMono
                            font.pixelSize: 20
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: searchInput.text.length === 0
                                text: "Search..."
                                color: launcherLoader.shell.colMuted
                                font.family: launcherLoader.shell.fontSans
                                font.pixelSize: 19
                            }

                            TextInput {
                                id: searchInput
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                color: launcherLoader.shell.colText
                                selectionColor: launcherLoader.shell.colPrimary
                                selectedTextColor: launcherLoader.shell.colOnPrimary
                                font.family: launcherLoader.shell.fontSans
                                font.pixelSize: 19
                                clip: true
                                focus: true

                                Component.onCompleted: forceActiveFocus()

                                onTextChanged: {
                                    launcherWin.query = text
                                    appList.lockKeyboard()
                                    appList.currentIndex = 0
                                    appList.positionViewAtBeginning()
                                }

                                Keys.onEscapePressed: launcherLoader.shell.closePopups()
                                Keys.onReturnPressed: launcherWin.launchCurrent()
                                Keys.onEnterPressed: launcherWin.launchCurrent()
                                Keys.onUpPressed: launcherWin.moveSelection(-1)
                                Keys.onDownPressed: launcherWin.moveSelection(1)
                                Keys.onTabPressed: event => {
                                    launcherWin.moveSelection(1)
                                    event.accepted = true
                                }
                                Keys.onBacktabPressed: event => {
                                    launcherWin.moveSelection(-1)
                                    event.accepted = true
                                }
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Delete) {
                                        launcherWin.expungeCurrent()
                                        event.accepted = true
                                    } else if (event.modifiers & Qt.ControlModifier) {
                                        if (event.key === Qt.Key_N || event.key === Qt.Key_J) {
                                            launcherWin.moveSelection(1)
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_P || event.key === Qt.Key_K) {
                                            launcherWin.moveSelection(-1)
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
                    color: Qt.rgba(launcherLoader.shell.colOutline.r, launcherLoader.shell.colOutline.g, launcherLoader.shell.colOutline.b, 0.45)
                }

                // Calculator result card (when query evaluates to a math result)
                Rectangle {
                    visible: launcherWin.calcResult.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.topMargin: 8
                    radius: 10
                    color: calcArea.containsMouse || launcherWin.filteredApps.length === 0 || launcherWin.query.trim().startsWith("=")
                        ? Qt.rgba(launcherLoader.shell.colPrimary.r, launcherLoader.shell.colPrimary.g, launcherLoader.shell.colPrimary.b, 0.22)
                        : launcherLoader.shell.colGlassSubtle
                    border.width: 1
                    border.color: launcherLoader.shell.colPrimary

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Text {
                            text: "󰃬"
                            color: launcherLoader.shell.colPrimary
                            font.family: launcherLoader.shell.fontMono
                            font.pixelSize: 20
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "= " + launcherWin.calcResult
                            color: launcherLoader.shell.colText
                            font.family: launcherLoader.shell.fontMono
                            font.pixelSize: 19
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "Enter to copy"
                            color: launcherLoader.shell.colMuted
                            font.family: launcherLoader.shell.fontSans
                            font.pixelSize: 12
                        }
                    }

                    MouseArea {
                        id: calcArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: launcherWin.copyCalcResult()
                    }
                }

                // App list
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 6

                    Text {
                        visible: launcherWin.filteredApps.length === 0 && launcherWin.calcResult.length === 0
                        anchors.centerIn: parent
                        text: launcherWin.query.trim().length > 0
                            ? ('Run "' + launcherWin.query.trim() + '"')
                            : "No applications"
                        color: launcherLoader.shell.colMuted
                        font.family: launcherLoader.shell.fontSans
                        font.pixelSize: 16
                    }

                    ListView {
                        id: appList
                        visible: launcherWin.filteredApps.length > 0
                        anchors.fill: parent
                        clip: true
                        spacing: 1
                        currentIndex: 0
                        property real lastMouseX: -1
                        property real lastMouseY: -1
                        property int parkedIndex: -1
                        property bool keyboardMode: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: launcherWin.filteredApps

                        function indexUnder(rootX, rootY) {
                            if (rootX < 0 || rootY < 0)
                                return -1
                            const local = mapFromItem(launcherCard, rootX, rootY)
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
                            id: appRow
                            required property var modelData
                            required property int index

                            readonly property bool isCurrent: appList.currentIndex === index

                            width: appList.width
                            height: 40
                            radius: 8
                            color: isCurrent
                                ? Qt.rgba(launcherLoader.shell.colPrimary.r, launcherLoader.shell.colPrimary.g, launcherLoader.shell.colPrimary.b, 0.20)
                                : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Image {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    source: launcherLoader.shell.resolveAppIcon(appRow.modelData.icon || appRow.modelData.id)
                                    sourceSize.width: 32
                                    sourceSize.height: 32
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: appRow.modelData.name || ""
                                    color: appRow.isCurrent ? launcherLoader.shell.colPrimary : launcherLoader.shell.colText
                                    font.family: launcherLoader.shell.fontSans
                                    font.pixelSize: 17
                                    font.weight: appRow.isCurrent ? Font.Medium : Font.Normal
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: false
                                cursorShape: Qt.PointingHandCursor
                                onClicked: launcherWin.launchEntry(appRow.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
