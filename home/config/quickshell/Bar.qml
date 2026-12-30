import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland

Variants {
    id: barVariants
    required property var shell

    model: Quickshell.screens

    PanelWindow {
        id: barWin

        required property var modelData
        readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
        readonly property var sortedWorkspaces: {
            const list = Hyprland.workspaces.values
            const out = []
            for (let i = 0; i < list.length; i++) {
                const ws = list[i]
                if (ws && ws.id > 0)
                    out.push(ws)
            }
            out.sort((a, b) => a.id - b.id)
            return out
        }
        readonly property string monitorWindowTitle: {
            const mon = hyprMonitor
            if (!mon || !mon.activeWorkspace)
                return ""
            const ws = mon.activeWorkspace
            const tops = ws.toplevels ? ws.toplevels.values : []
            if (tops.length === 0)
                return ""
            for (let i = 0; i < tops.length; i++) {
                if (tops[i] && tops[i].activated)
                    return tops[i].title || ""
            }
            const active = Hyprland.activeToplevel
            if (active && active.workspace && active.workspace.id === ws.id)
                return active.title || ""
            // Unfocused monitor: show the most recently focused window on this workspace
            let best = null
            let bestHist = 999999
            for (let i = 0; i < tops.length; i++) {
                const t = tops[i]
                if (!t)
                    continue
                const h = (t.lastIpcObject && t.lastIpcObject.focusHistoryID !== undefined)
                    ? Number(t.lastIpcObject.focusHistoryID)
                    : 999998
                if (!best || h < bestHist) {
                    best = t
                    bestHist = h
                }
            }
            return best ? (best.title || "") : ""
        }

        property bool showAltDate: false

        screen: modelData

        anchors {
            top: true
            left: true
            right: true
        }

        implicitHeight: 36
        exclusiveZone: 36
        exclusionMode: ExclusionMode.Normal
        color: "transparent"
        WlrLayershell.namespace: "quickshell-bar"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            color: barVariants.shell.barBg

            // Subtle bottom separator when bar has a translucent scrim
            Rectangle {
                visible: barVariants.shell.barMode !== "dark_transparent"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.10)
            }

            // ---------- LEFT: Workspaces + Active Window Title ----------
            RowLayout {
                id: leftRow
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Workspaces strip with real app icons
                Row {
                    id: wsRow
                    spacing: 4

                    WheelHandler {
                        onWheel: event => {
                            if (event.angleDelta.y > 0)
                                barVariants.shell.stepWorkspace(-1)
                            else if (event.angleDelta.y < 0)
                                barVariants.shell.stepWorkspace(1)
                        }
                    }

                    Repeater {
                        model: barWin.sortedWorkspaces

                        delegate: Rectangle {
                            id: wsPill
                            required property var modelData
                            readonly property bool isActive: !!(modelData && (modelData.focused || modelData.active))
                            readonly property var wins: (modelData && modelData.toplevels) ? modelData.toplevels.values : []

                            height: 28
                            width: Math.max(30, wsContent.implicitWidth + 8)
                            radius: 7
                            color: wsHover.hovered
                                ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.22)
                                : isActive
                                    ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                                    : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: 140 }
                            }

                            HoverHandler { id: wsHover }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: barVariants.shell.focusWorkspace(wsPill.modelData)
                            }

                            Row {
                                id: wsContent
                                anchors.centerIn: parent
                                spacing: 3

                                Repeater {
                                    model: wsPill.wins

                                    delegate: Rectangle {
                                        id: winIconWrap
                                        required property var modelData
                                        readonly property string appIconSource: {
                                            const top = modelData
                                            if (!top)
                                                return ""
                                            const appId = (top.wayland && top.wayland.appId)
                                                ? top.wayland.appId
                                                : (top.lastIpcObject ? (top.lastIpcObject["class"] || top.lastIpcObject.initialClass || "") : "")
                                            return barVariants.shell.resolveAppIcon(appId)
                                        }

                                        width: 22
                                        height: 22
                                        radius: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: "transparent"

                                        Image {
                                            anchors.centerIn: parent
                                            width: 19
                                            height: 19
                                            source: winIconWrap.appIconSource
                                            sourceSize.width: 26
                                            sourceSize.height: 26
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            asynchronous: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: barVariants.shell.focusWindowOnWorkspace(wsPill.modelData, winIconWrap.modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Active window title on this monitor
                Text {
                    readonly property real availableWidth: Math.min(400, (barWin.width - centerPill.width) / 2 - wsRow.width - 42)
                    visible: barWin.monitorWindowTitle.length > 0 && availableWidth >= 40
                    Layout.leftMargin: 6
                    Layout.maximumWidth: Math.max(0, availableWidth)
                    text: barWin.monitorWindowTitle
                    color: barVariants.shell.barFg
                    style: Text.Raised
                    styleColor: barVariants.shell.barShadow
                    font.family: barVariants.shell.fontSans
                    font.pixelSize: 15
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            // ---------- CENTER: Clock (click -> Calendar popup) ----------
            Rectangle {
                id: centerPill
                anchors.centerIn: parent
                height: 28
                width: clockLabel.implicitWidth + 16
                radius: 7
                color: (barVariants.shell.activePopup === "calendar" && barVariants.shell.activePopupScreen === barWin.modelData)
                    ? Qt.rgba(barVariants.shell.barPrimary.r, barVariants.shell.barPrimary.g, barVariants.shell.barPrimary.b, 0.24)
                    : clockArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                Behavior on color { ColorAnimation { duration: 140 } }

                Text {
                    id: clockLabel
                    anchors.centerIn: parent
                    text: barWin.showAltDate
                        ? ("  " + Qt.formatDate(barVariants.shell.now, "dd.MM.yyyy"))
                        : ("  " + Qt.formatTime(barVariants.shell.now, "HH:mm"))
                    color: barVariants.shell.barFg
                    style: Text.Raised
                    styleColor: barVariants.shell.barShadow
                    font.family: barVariants.shell.fontMono
                    font.pixelSize: 16
                    font.bold: true
                }

                MouseArea {
                    id: clockArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            barWin.showAltDate = !barWin.showAltDate
                        } else {
                            barVariants.shell.togglePopup("calendar", barWin.modelData)
                        }
                    }
                }
            }

            // ---------- RIGHT: MPRIS, Network, Bluetooth, Audio, Mic, Battery, Tray, Bell ----------
            RowLayout {
                id: rightRow
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                // Screen Recording indicator pill (click to stop)
                Rectangle {
                    id: recPill
                    readonly property bool finalizing: !barVariants.shell.isRecording && barVariants.shell.recordingPhase === "finalizing"
                    visible: barVariants.shell.isRecording || finalizing
                    height: 28
                    implicitWidth: recRow.implicitWidth + 14
                    radius: 7
                    color: recArea.containsMouse && barVariants.shell.isRecording
                        ? Qt.rgba(barVariants.shell.barError.r, barVariants.shell.barError.g, barVariants.shell.barError.b, 0.34)
                        : Qt.rgba(barVariants.shell.barError.r, barVariants.shell.barError.g, barVariants.shell.barError.b, 0.20)

                    Row {
                        id: recRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            id: recDot
                            width: 8
                            height: 8
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: barVariants.shell.barError

                            SequentialAnimation on opacity {
                                running: barVariants.shell.isRecording
                                loops: Animation.Infinite
                                onRunningChanged: {
                                    if (!running)
                                        recDot.opacity = 1.0
                                }
                                NumberAnimation { to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0;  duration: 600; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            text: {
                                if (recPill.finalizing)
                                    return "SAVING"
                                const s = barVariants.shell.recordingElapsed
                                if (s > 0) {
                                    const m = Math.floor(s / 60)
                                    const r = s % 60
                                    return "REC " + m + ":" + (r < 10 ? "0" : "") + r
                                }
                                return "REC"
                            }
                            color: barVariants.shell.barError
                            style: Text.Raised
                            styleColor: barVariants.shell.barShadow
                            font.family: barVariants.shell.fontMono
                            font.pixelSize: 13
                            font.bold: true
                        }
                    }

                    MouseArea {
                        id: recArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: barVariants.shell.isRecording ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (barVariants.shell.isRecording)
                                barVariants.shell.toggleRecording("region")
                        }
                    }
                }

                // Caffeine active indicator pill (click to disable)
                Rectangle {
                    visible: barVariants.shell.caffeineEnabled
                    height: 28
                    width: 28
                    radius: 7
                    color: cafArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "󰅶"
                        color: barVariants.shell.barSecondary
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 16
                    }

                    MouseArea {
                        id: cafArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barVariants.shell.toggleCaffeine()
                    }
                }

                // MPRIS pill
                Rectangle {
                    id: mprisPill
                    readonly property var player: barVariants.shell.activeMediaPlayer
                    visible: player !== null && (player.trackTitle || "").trim().length > 0
                    height: 28
                    implicitWidth: Math.min(280, Math.max(80, Math.floor(barWin.width * 0.22)), mprisText.implicitWidth + 16)
                    radius: 7
                    color: (barVariants.shell.activePopup === "media" && barVariants.shell.activePopupScreen === barWin.modelData)
                        ? Qt.rgba(barVariants.shell.barPrimary.r, barVariants.shell.barPrimary.g, barVariants.shell.barPrimary.b, 0.24)
                        : mprisArea.containsMouse
                            ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                            : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: mprisText
                        anchors.centerIn: parent
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        text: {
                            const p = mprisPill.player
                            if (!p)
                                return ""
                            const icon = p.isPlaying ? barVariants.shell.playerGlyph(p) : ""
                            const title = (p.trackTitle || "").trim()
                            const artist = (p.trackArtist || "").trim()
                            const label = artist ? (title + " — " + artist) : title
                            return icon + "  " + label
                        }
                        color: (mprisPill.player && mprisPill.player.isPlaying)
                            ? barVariants.shell.barSecondary
                            : barVariants.shell.barFgMuted
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 15
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    WheelHandler {
                        onWheel: event => {
                            const p = mprisPill.player
                            if (!p)
                                return
                            if (event.angleDelta.y > 0 && p.canGoNext)
                                p.next()
                            else if (event.angleDelta.y < 0 && p.canGoPrevious)
                                p.previous()
                        }
                    }

                    MouseArea {
                        id: mprisArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            const p = mprisPill.player
                            if (!p)
                                return
                            if (mouse.button === Qt.MiddleButton) {
                                if (p.canTogglePlaying)
                                    p.togglePlaying()
                            } else if (mouse.button === Qt.RightButton) {
                                if (p.canGoNext)
                                    p.next()
                            } else {
                                barVariants.shell.togglePopup("media", barWin.modelData)
                            }
                        }
                    }
                }

                // Network pill
                Rectangle {
                    height: 28
                    implicitWidth: netText.implicitWidth + 12
                    radius: 7
                    color: netArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: netText
                        anchors.centerIn: parent
                        text: barVariants.shell.networkSummary
                        color: barVariants.shell.networkConnected ? barVariants.shell.barTertiary : barVariants.shell.barFgMuted
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 15
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: netArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barVariants.shell.openControlCenter("network", barWin.modelData)
                    }
                }

                // Bluetooth pill
                Rectangle {
                    visible: Bluetooth.defaultAdapter !== null
                    height: 28
                    implicitWidth: btText.implicitWidth + 12
                    radius: 7
                    color: btArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: btText
                        anchors.centerIn: parent
                        text: barVariants.shell.bluetoothSummary
                        color: (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled)
                            ? barVariants.shell.barSecondary
                            : barVariants.shell.barFgMuted
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 15
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: btArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barVariants.shell.openControlCenter("bluetooth", barWin.modelData)
                    }
                }

                // Speaker Volume pill
                Rectangle {
                    height: 28
                    implicitWidth: volText.implicitWidth + 12
                    radius: 7
                    color: volArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: volText
                        anchors.centerIn: parent
                        text: barVariants.shell.speakerSummary
                        color: barVariants.shell.speakerMuted ? barVariants.shell.barFgMuted : barVariants.shell.barPrimary
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 15
                        textFormat: Text.PlainText
                    }

                    WheelHandler {
                        onWheel: event => {
                            if (event.angleDelta.y > 0)
                                barVariants.shell.adjustSpeakerVolume(0.05)
                            else if (event.angleDelta.y < 0)
                                barVariants.shell.adjustSpeakerVolume(-0.05)
                        }
                    }

                    MouseArea {
                        id: volArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton)
                                barVariants.shell.toggleSpeakerMute()
                            else
                                barVariants.shell.openControlCenter("audio", barWin.modelData)
                        }
                    }
                }

                // Microphone pill
                Rectangle {
                    height: 28
                    implicitWidth: micText.implicitWidth + 12
                    radius: 7
                    color: micArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: micText
                        anchors.centerIn: parent
                        text: barVariants.shell.micSummary
                        color: barVariants.shell.micMuted ? barVariants.shell.barFgMuted : barVariants.shell.barFg
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 15
                        textFormat: Text.PlainText
                    }

                    WheelHandler {
                        onWheel: event => {
                            if (event.angleDelta.y > 0)
                                barVariants.shell.adjustMicVolume(0.05)
                            else if (event.angleDelta.y < 0)
                                barVariants.shell.adjustMicVolume(-0.05)
                        }
                    }

                    MouseArea {
                        id: micArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton)
                                barVariants.shell.toggleMicMute()
                            else
                                barVariants.shell.openControlCenter("audio", barWin.modelData)
                        }
                    }
                }

                // Battery pill
                Rectangle {
                    visible: barVariants.shell.hasBattery
                    height: 28
                    implicitWidth: batText.implicitWidth + 12
                    radius: 7
                    color: batArea.containsMouse
                        ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: batText
                        anchors.centerIn: parent
                        text: barVariants.shell.batterySummary
                        color: {
                            if (barVariants.shell.batteryCritical)
                                return barVariants.shell.barError
                            if (barVariants.shell.batteryWarning)
                                return barVariants.shell.barTertiary
                            return barVariants.shell.barPrimary
                        }
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 15
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: batArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.MiddleButton)
                                barVariants.shell.cyclePowerProfile()
                            else
                                barVariants.shell.openControlCenter("", barWin.modelData)
                        }
                    }
                }

                // System Tray
                Row {
                    visible: SystemTray.items.values.length > 0
                    spacing: 4
                    Layout.leftMargin: 2

                    Repeater {
                        model: SystemTray.items.values

                        delegate: Rectangle {
                            id: trayWrap
                            required property var modelData
                            width: 24
                            height: 28
                            radius: 6
                            color: trayArea.containsMouse
                                ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.16)
                                : "transparent"

                            Image {
                                anchors.centerIn: parent
                                width: 17
                                height: 17
                                source: (trayWrap.modelData && trayWrap.modelData.icon) ? trayWrap.modelData.icon : ""
                                sourceSize.width: 24
                                sourceSize.height: 24
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            MouseArea {
                                id: trayArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    const item = trayWrap.modelData
                                    if (!item)
                                        return
                                    const pt = trayWrap.mapToItem(null, Math.round(trayWrap.width / 2), barWin.height)
                                    const rightMargin = Math.max(8, Math.round(barWin.width - pt.x - 120))
                                    if (mouse.button === Qt.RightButton) {
                                        if (item.hasMenu)
                                            barVariants.shell.openTrayMenu(item, barWin.modelData, rightMargin)
                                    } else if (mouse.button === Qt.MiddleButton) {
                                        item.secondaryActivate()
                                    } else {
                                        barVariants.shell.activateTrayItem(item, barWin.modelData, rightMargin)
                                    }
                                }
                            }
                        }
                    }
                }

                // Control Center & Notification Bell button
                Rectangle {
                    id: bellPill
                    height: 28
                    width: 30
                    radius: 7
                    color: (barVariants.shell.activePopup === "control-center" && barVariants.shell.activePopupScreen === barWin.modelData)
                        ? Qt.rgba(barVariants.shell.barPrimary.r, barVariants.shell.barPrimary.g, barVariants.shell.barPrimary.b, 0.28)
                        : bellArea.containsMouse
                            ? Qt.rgba(barVariants.shell.barFg.r, barVariants.shell.barFg.g, barVariants.shell.barFg.b, 0.18)
                            : "transparent"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        anchors.centerIn: parent
                        text: barVariants.shell.dndEnabled ? "󰂛" : "󰂚"
                        color: barVariants.shell.dndEnabled
                            ? barVariants.shell.barFgMuted
                            : (barVariants.shell.unreadNotifications > 0 ? barVariants.shell.barPrimary : barVariants.shell.barFg)
                        style: Text.Raised
                        styleColor: barVariants.shell.barShadow
                        font.family: barVariants.shell.fontMono
                        font.pixelSize: 17
                    }

                    // Unread indicator dot
                    Rectangle {
                        visible: !barVariants.shell.dndEnabled && barVariants.shell.unreadNotifications > 0
                        width: 7
                        height: 7
                        radius: 4
                        color: barVariants.shell.barPrimary
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 4
                        anchors.rightMargin: 4
                    }

                    MouseArea {
                        id: bellArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                barVariants.shell.dndEnabled = !barVariants.shell.dndEnabled
                            else
                                barVariants.shell.togglePopup("control-center", barWin.modelData)
                        }
                    }
                }
            }
        }
    }
}
