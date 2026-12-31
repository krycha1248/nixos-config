import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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
        property var parsedShortcuts: []

        function prettyKey(raw) {
            return raw
                .replace(/\bSPACE\b/g, "Space")
                .replace(/\bperiod\b/g, ".")
                .replace(/\bSHIFT\s*\+\s*slash\b/g, "?")
                .replace(/\bslash\b/g, "/")
                .replace(/\bgrave\b/g, "`")
                .replace(/\bmouse:272\b/g, "LMB")
                .replace(/\bmouse:273\b/g, "RMB")
                .replace(/\bmouse:274\b/g, "MMB")
                .replace(/\bmouse_up\b/g, "Scroll Up")
                .replace(/\bmouse_down\b/g, "Scroll Down")
                .replace(/\s*\+\s*/g, " + ")
                .trim()
        }

        function prettyMonitorDir(d) {
            if (d === "l") return "left monitor"
            if (d === "r") return "right monitor"
            if (d === "u") return "upper monitor"
            if (d === "d") return "lower monitor"
            return "monitor " + d
        }

        function describeAction(action, loopRange) {
            const a = action.trim()

            // hl.dsp.exec_cmd("...")
            const execM = a.match(/hl\.dsp\.exec_cmd\(\s*["']([^"']+)["']\s*\)/)
            if (execM) {
                const cmd = execM[1].trim()
                const qsM = cmd.match(/call\s+shell\s+([a-zA-Z0-9_]+)/)
                if (qsM) {
                    return qsM[1]
                        .replace(/([a-z])([A-Z])/g, "$1 $2")
                        .replace(/^./, c => c.toUpperCase())
                }
                return cmd
            }

            if (a.indexOf("hl.dsp.window.close") !== -1)
                return "Close active window"
            if (a.indexOf("hl.dsp.window.fullscreen") !== -1)
                return "Toggle fullscreen"
            if (a.indexOf("hl.dsp.window.float") !== -1)
                return "Toggle floating"
            if (a.indexOf("hl.dsp.window.drag") !== -1)
                return "Drag window"

            if (a.indexOf("hl.dsp.window.resize") !== -1) {
                const xm = a.match(/\bx\s*=\s*(-?\d+)/)
                const ym = a.match(/\by\s*=\s*(-?\d+)/)
                if (xm || ym) {
                    const x = xm ? Number(xm[1]) : 0
                    const y = ym ? Number(ym[1]) : 0
                    if (x < 0) return "Resize window left"
                    if (x > 0) return "Resize window right"
                    if (y < 0) return "Resize window up"
                    if (y > 0) return "Resize window down"
                }
                return "Resize window"
            }

            if (a.indexOf("hl.dsp.window.move") !== -1) {
                const dm = a.match(/direction\s*=\s*["']([^"']+)["']/)
                if (dm) return "Move window " + dm[1]
                const mm = a.match(/monitor\s*=\s*["']([^"']+)["']/)
                if (mm) return "Move window to " + prettyMonitorDir(mm[1])
                const sm = a.match(/workspace\s*=\s*["']special:([^"']+)["']/)
                if (sm) return "Move window to scratchpad (" + sm[1] + ")"
                if (loopRange && /workspace\s*=\s*[a-zA-Z_]/.test(a))
                    return "Move window to workspace " + loopRange
                const wm = a.match(/workspace\s*=\s*["']?([^"',}\s]+)["']?/)
                if (wm) return "Move window to workspace " + wm[1]
                return "Move window"
            }

            if (a.indexOf("hl.dsp.workspace.toggle_special") !== -1) {
                const sm = a.match(/toggle_special\(\s*["']([^"']+)["']\s*\)/)
                return sm ? ("Toggle scratchpad (" + sm[1] + ")") : "Toggle scratchpad"
            }

            if (a.indexOf("hl.dsp.workspace.move") !== -1) {
                const mm = a.match(/monitor\s*=\s*["']([^"']+)["']/)
                if (mm) return "Move workspace to " + prettyMonitorDir(mm[1])
                return "Move workspace"
            }

            if (a.indexOf("hl.dsp.focus") !== -1) {
                const dm = a.match(/direction\s*=\s*["']([^"']+)["']/)
                if (dm) return "Focus " + dm[1]
                if (loopRange && /workspace\s*=\s*[a-zA-Z_]/.test(a))
                    return "Switch to workspace " + loopRange
                const wm = a.match(/workspace\s*=\s*["']?([^"',}\s]+)["']?/)
                if (wm) return wm[1] === "previous" ? "Switch to previous workspace" : ("Switch to workspace " + wm[1])
                return "Focus"
            }

            if (a.indexOf("hl.dsp.layout") !== -1) {
                const lm = a.match(/layout\(\s*["']([^"']+)["']\s*\)/)
                return lm ? ("Layout: " + lm[1]) : "Layout action"
            }

            if (a.indexOf("hl.plugin.hyprcapture.") !== -1) {
                const hm = a.match(/hl\.plugin\.hyprcapture\.([a-zA-Z0-9_]+)\(\s*(?:["']([^"']+)["'])?/)
                if (hm) {
                    const fn = hm[1]
                    const arg = hm[2] || ""
                    if (fn === "open_editor") return arg ? ("Screenshot " + arg + " (edit)") : "Screenshot (edit)"
                    if (fn === "open") return arg ? ("Screenshot " + arg) : "Screenshot"
                    if (fn === "record_toggle") return arg ? ("Record " + arg + " (toggle)") : "Record (toggle)"
                    if (fn === "record") return arg ? ("Record " + arg) : "Record"
                }
            }

            if (a.indexOf("hl.plugin.macos_zoom.") !== -1) {
                const zm = a.match(/adjust\(\s*["']([^"']+)["']\s*\)/)
                return zm ? ("Screen zoom: " + zm[1]) : "Screen zoom"
            }

            return a
        }

        function resolveKeyExpr(expr, mainMod, loopVar, loopRange) {
            const parts = expr.split("..")
            let out = ""
            for (let i = 0; i < parts.length; i++) {
                const p = parts[i].trim()
                if ((p.startsWith('"') && p.endsWith('"')) || (p.startsWith("'") && p.endsWith("'"))) {
                    out += p.slice(1, -1)
                } else if (p === "mainMod") {
                    out += mainMod
                } else if (loopVar && p === loopVar && loopRange) {
                    out += loopRange
                } else {
                    out += p
                }
            }
            return prettyKey(out)
        }

        function parseHyprlandLua(src) {
            const lines = (src || "").split(/\r?\n/)
            const items = []
            let mainMod = "SUPER"
            let section = "Keybinds"
            let pendingComment = ""
            let loopVar = ""
            let loopRange = ""
            let loopDepth = 0
            let inGesture = false
            let gestureBuf = ""
            let inBind = false
            let bindBuf = ""
            let bindDepth = 0
            let bindComment = ""
            let inMacosZoom = false
            let macosZoomDepth = 0
            let macosZoomRaw = true
            let macosZoomMod = ""
            let macosZoomItem = null

            function parenDelta(line) {
                let d = 0
                let inStr = ""
                for (let ci = 0; ci < line.length; ci++) {
                    const ch = line[ci]
                    if (inStr) {
                        if (ch === "\\" && ci + 1 < line.length) ci++
                        else if (ch === inStr) inStr = ""
                        continue
                    }
                    if (ch === '"' || ch === "'") inStr = ch
                    else if (ch === "-" && ci + 1 < line.length && line[ci + 1] === "-") break
                    else if (ch === "(") d++
                    else if (ch === ")") d--
                }
                return d
            }

            function braceDelta(line) {
                let d = 0
                let inStr = ""
                for (let ci = 0; ci < line.length; ci++) {
                    const ch = line[ci]
                    if (inStr) {
                        if (ch === "\\" && ci + 1 < line.length) ci++
                        else if (ch === inStr) inStr = ""
                        continue
                    }
                    if (ch === '"' || ch === "'") inStr = ch
                    else if (ch === "-" && ci + 1 < line.length && line[ci + 1] === "-") break
                    else if (ch === "{") d++
                    else if (ch === "}") d--
                }
                return d
            }

            function emitBind(fullBind, comment) {
                const inner = fullBind.trim().slice("hl.bind(".length).replace(/\)\s*$/, "")
                let depth = 0
                let inStr = ""
                let firstComma = -1
                for (let ci = 0; ci < inner.length; ci++) {
                    const ch = inner[ci]
                    if (inStr) {
                        if (ch === "\\" && ci + 1 < inner.length) {
                            ci++
                        } else if (ch === inStr) {
                            inStr = ""
                        }
                        continue
                    }
                    if (ch === '"' || ch === "'") {
                        inStr = ch
                    } else if (ch === "(" || ch === "{" || ch === "[") {
                        depth++
                    } else if (ch === ")" || ch === "}" || ch === "]") {
                        depth--
                    } else if (ch === "," && depth === 0) {
                        firstComma = ci
                        break
                    }
                }

                if (firstComma > 0) {
                    const keyExpr = inner.slice(0, firstComma).trim()
                    const rest = inner.slice(firstComma + 1).trim()
                    const descM = rest.match(/\bdesc\s*=\s*["']([^"']+)["']/)
                    const keys = resolveKeyExpr(keyExpr, mainMod, loopVar, loopRange)
                    const desc = descM
                        ? descM[1]
                        : (comment.length > 0 ? comment : describeAction(rest, loopRange))

                    items.push({
                        cat: section,
                        keys: keys,
                        desc: desc
                    })
                }
            }

            for (let i = 0; i < lines.length; i++) {
                const trimmed = lines[i].trim()

                // Track macos_zoom plugin config to surface modifier + Scroll
                if (!inMacosZoom && /\bmacos_zoom\s*=\s*\{/.test(trimmed)) {
                    inMacosZoom = true
                    macosZoomDepth = braceDelta(trimmed)
                    macosZoomRaw = true
                    macosZoomMod = "CTRL"
                    continue
                }
                if (inMacosZoom) {
                    const rawM = trimmed.match(/\braw_scroll\s*=\s*(true|false)/)
                    if (rawM) macosZoomRaw = (rawM[1] === "true")
                    const modZM = trimmed.match(/\bmodifier\s*=\s*["']([^"']+)["']/)
                    if (modZM) macosZoomMod = modZM[1]
                    macosZoomDepth += braceDelta(trimmed)
                    if (macosZoomDepth <= 0) {
                        inMacosZoom = false
                        if (macosZoomRaw && macosZoomMod) {
                            macosZoomItem = {
                                cat: "Devices & Gestures",
                                keys: prettyKey(macosZoomMod + " + Scroll"),
                                desc: "Continuous screen zoom"
                            }
                        }
                    }
                    continue
                }

                // Multi-line hl.bind(...)
                if (inBind) {
                    bindBuf += " " + trimmed
                    bindDepth += parenDelta(trimmed)
                    if (bindDepth <= 0) {
                        inBind = false
                        emitBind(bindBuf, bindComment)
                        bindBuf = ""
                        bindComment = ""
                    }
                    continue
                }

                // Main modifier variable
                const modM = trimmed.match(/^local\s+mainMod\s*=\s*["']([^"']+)["']/)
                if (modM) {
                    mainMod = modM[1]
                    continue
                }

                // Section header: -- ---------- Title ----------
                const secM = trimmed.match(/^--\s*-{3,}\s*(.+?)\s*-{3,}\s*$/)
                if (secM) {
                    section = secM[1].trim()
                    pendingComment = ""
                    continue
                }

                // Numeric for-loop: for i = 1, 9 do
                const forM = trimmed.match(/^for\s+([a-zA-Z_]\w*)\s*=\s*(\d+)\s*,\s*(\d+)\s+do\b/)
                if (forM) {
                    loopVar = forM[1]
                    loopRange = forM[2] + ".." + forM[3]
                    loopDepth = 1
                    pendingComment = ""
                    continue
                }
                if (loopVar) {
                    const codeOnly = trimmed.replace(/--.*$/, "")
                    const opens = (codeOnly.match(/\b(then|do|function)\b/g) || []).length
                    const closes = (codeOnly.match(/\bend\b/g) || []).length
                    loopDepth += opens - closes
                    if (loopDepth <= 0) {
                        loopVar = ""
                        loopRange = ""
                        loopDepth = 0
                        if (trimmed === "end")
                            continue
                    }
                }

                // Multi-line hl.gesture({ ... })
                if (inGesture || trimmed.startsWith("hl.gesture(")) {
                    inGesture = true
                    gestureBuf += " " + trimmed
                    if (trimmed.indexOf(")") !== -1) {
                        inGesture = false
                        const fm = gestureBuf.match(/fingers\s*=\s*(\d+)/)
                        const dm = gestureBuf.match(/direction\s*=\s*["']([^"']+)["']/)
                        const am = gestureBuf.match(/action\s*=\s*["']([^"']+)["']/)
                        const mm = gestureBuf.match(/mods\s*=\s*["']([^"']+)["']/)
                        if (fm && dm && am) {
                            const prefix = mm ? (mm[1] + " + ") : ""
                            items.push({
                                cat: section,
                                keys: prefix + fm[1] + "-finger " + dm[1],
                                desc: pendingComment || ("Gesture: " + am[1])
                            })
                        }
                        gestureBuf = ""
                        pendingComment = ""
                    }
                    continue
                }

                // Comment immediately above a bind
                if (trimmed.startsWith("--")) {
                    const txt = trimmed.replace(/^--+\s*/, "").trim()
                    if (txt.length > 0 && !txt.startsWith("==="))
                        pendingComment = txt
                    continue
                }

                // Blank line resets pending comment
                if (trimmed.length === 0) {
                    pendingComment = ""
                    continue
                }

                // hl.bind(<keyExpr>, <action>[, { ... }])
                if (trimmed.startsWith("hl.bind(")) {
                    const d = parenDelta(trimmed)
                    if (d > 0) {
                        inBind = true
                        bindBuf = trimmed
                        bindDepth = d
                        bindComment = pendingComment
                    } else {
                        emitBind(trimmed, pendingComment)
                    }
                    pendingComment = ""
                }
            }

            if (macosZoomItem) {
                let insertIdx = -1
                for (let j = 0; j < items.length; j++) {
                    if (items[j].cat === macosZoomItem.cat)
                        insertIdx = j + 1
                }
                if (insertIdx >= 0)
                    items.splice(insertIdx, 0, macosZoomItem)
                else
                    items.push(macosZoomItem)
            }

            return items
        }

        FileView {
            id: hyprLuaFile
            path: Quickshell.env("HOME") + "/.config/hypr/hyprland.lua"
            onLoaded: {
                shortcutsWin.parsedShortcuts = shortcutsWin.parseHyprlandLua(hyprLuaFile.text())
            }
        }

        readonly property var filteredRows: {
            const q = query.trim().toLowerCase()
            const rows = []
            let lastCat = ""
            for (let i = 0; i < parsedShortcuts.length; i++) {
                const it = parsedShortcuts[i]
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

        implicitWidth: Math.min(680, screen ? screen.width - 48 : 680)
        implicitHeight: Math.min(540, screen ? screen.height - 80 : 540)

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: shortcutsLoader.shell.radiusModal
            color: shortcutsLoader.shell.colGlass

            HyprBorder {
                shell: shortcutsLoader.shell
                radius: shortcutsLoader.shell.radiusModal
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
                            font.family: shortcutsLoader.shell.fontMono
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
                                font.family: shortcutsLoader.shell.fontSans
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
                                font.family: shortcutsLoader.shell.fontSans
                                font.pixelSize: 18
                                clip: true
                                focus: true

                                Component.onCompleted: forceActiveFocus()

                                onTextChanged: {
                                    shortcutsWin.query = text
                                    shortcutsList.positionViewAtBeginning()
                                }

                                Keys.onEscapePressed: shortcutsLoader.shell.closePopups()
                                Keys.onUpPressed: shortcutsList.scrollBy(-40)
                                Keys.onDownPressed: shortcutsList.scrollBy(40)
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_PageUp) {
                                        shortcutsList.scrollBy(-240)
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_PageDown) {
                                        shortcutsList.scrollBy(240)
                                        event.accepted = true
                                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
                                        filterInput.text = ""
                                        event.accepted = true
                                    }
                                }
                            }
                        }

                        Text {
                            text: "ESC"
                            color: shortcutsLoader.shell.colMuted
                            font.family: shortcutsLoader.shell.fontMono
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
                    id: shortcutsList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 10
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: shortcutsWin.filteredRows

                    function scrollBy(delta) {
                        const maxY = Math.max(0, contentHeight - height)
                        contentY = Math.max(0, Math.min(maxY, contentY + delta))
                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    Text {
                        visible: shortcutsWin.filteredRows.length === 0
                        anchors.centerIn: parent
                        text: "No matching shortcuts"
                        color: shortcutsLoader.shell.colMuted
                        font.family: shortcutsLoader.shell.fontSans
                        font.pixelSize: 14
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
                            font.family: shortcutsLoader.shell.fontSans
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
                                Layout.preferredWidth: Math.max(196, keyLbl.implicitWidth + 16)
                                radius: 7
                                color: shortcutsLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: Qt.rgba(shortcutsLoader.shell.colOutline.r, shortcutsLoader.shell.colOutline.g, shortcutsLoader.shell.colOutline.b, 0.6)

                                Text {
                                    id: keyLbl
                                    anchors.centerIn: parent
                                    text: modelData.keys || ""
                                    color: shortcutsLoader.shell.colText
                                    font.family: shortcutsLoader.shell.fontMono
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.desc || ""
                                color: shortcutsLoader.shell.colMuted
                                font.family: shortcutsLoader.shell.fontSans
                                font.pixelSize: 14
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }
}
