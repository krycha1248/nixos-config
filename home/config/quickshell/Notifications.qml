import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Wayland

Scope {
    id: notifRoot
    required property var shell

    // Native MPRIS media toast state (suppressed when player window is focused)
    property bool mprisReady: false
    property bool mediaToastVisible: false
    property bool mediaToastHovered: false
    property var mediaToastPlayer: null
    property var mediaToastScreen: null
    property string mediaToastTitle: ""
    property string mediaToastSubtitle: ""
    property string mediaToastArt: ""

    // Persistent in-place OSD card (volume / brightness / mic / power profile)
    property bool osdVisible: false
    property bool osdHovered: false
    property var osdScreen: null
    property string osdTitle: ""
    property string osdBody: ""
    property string osdIcon: ""
    property bool osdIconTint: false
    property real osdProgress: -1
    property int osdHeight: 84

    // Per-notification height & screen cache for independent PanelWindow stacking
    property var notifHeights: ({})
    property var notifScreens: ({})
    property int notifLayoutVersion: 0

    function resolveNotificationIcon(notif) {
        if (!notif)
            return ""
        if (notif.image && notif.image.length > 0)
            return notif.image
        if (notif.appIcon && notif.appIcon.length > 0) {
            const icon = notif.appIcon
            if (icon.startsWith("file://") || icon.startsWith("image://") || icon.startsWith("http://") || icon.startsWith("https://"))
                return icon
            if (icon.startsWith("/"))
                return "file://" + icon.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F")
            const resolved = Quickshell.iconPath(icon, true)
            if (resolved && resolved.length > 0)
                return resolved
        }
        if (notif.desktopEntry && notif.desktopEntry.length > 0) {
            const resolved = Quickshell.iconPath(notif.desktopEntry, true)
            if (resolved && resolved.length > 0)
                return resolved
        }
        return ""
    }

    function isSymbolicIconSource(src) {
        return !!src && src.indexOf("-symbolic") !== -1
    }

    function focusNotificationApp(notif) {
        if (!notif)
            return false
        Hyprland.refreshToplevels()
        const list = Hyprland.toplevels.values
        if (!list || list.length === 0)
            return false

        const senderPid = (notif.hints && notif.hints["sender-pid"] !== undefined)
            ? Number(notif.hints["sender-pid"])
            : 0
        const candidates = [
            String(notif.desktopEntry || "").toLowerCase().replace(/\.desktop$/, ""),
            String(notif.appName || "").toLowerCase()
        ].filter(s => s.length > 0)

        let best = null
        let bestRank = 999
        let bestHist = 999999

        for (let i = 0; i < list.length; i++) {
            const top = list[i]
            if (!top || !top.address)
                continue
            const ipc = top.lastIpcObject || ({})
            const pid = Number(ipc.pid || 0)
            const hist = (ipc.focusHistoryID !== undefined) ? Number(ipc.focusHistoryID) : 99999
            const classes = [
                (top.wayland && top.wayland.appId ? String(top.wayland.appId) : "").toLowerCase(),
                String(ipc["class"] || "").toLowerCase(),
                String(ipc.initialClass || "").toLowerCase()
            ].filter(s => s.length > 0)

            let rank = 999
            if (senderPid > 0 && pid === senderPid) {
                rank = 0
            } else {
                for (let c = 0; c < candidates.length; c++) {
                    const cand = candidates[c]
                    for (let k = 0; k < classes.length; k++) {
                        if (classes[k] === cand) {
                            rank = Math.min(rank, 1)
                        } else if (classes[k].indexOf(cand) !== -1 || cand.indexOf(classes[k]) !== -1) {
                            rank = Math.min(rank, 2)
                        }
                    }
                }
            }

            if (rank < bestRank || (rank === bestRank && hist < bestHist)) {
                best = top
                bestRank = rank
                bestHist = hist
            }
        }

        if (!best || bestRank >= 999)
            return false
        notifRoot.shell.focusWindowOnWorkspace(best.workspace, best)
        return true
    }

    function resolveOsdIcon(notif) {
        if (!notif)
            return ""
        if (notif.appIcon && notif.appIcon.length > 0) {
            const icon = notif.appIcon
            if (!icon.startsWith("/") && !icon.includes("://")) {
                if (!icon.endsWith("-symbolic")) {
                    const sym = Quickshell.iconPath(icon + "-symbolic", true)
                    if (sym && sym.length > 0)
                        return sym
                }
            }
        }
        return resolveNotificationIcon(notif)
    }

    function notificationTimeoutMs(notif) {
        if (!notif)
            return 6000
        if (notif.urgency === NotificationUrgency.Critical)
            return 0
        if (notif.expireTimeout === 0)
            return 0
        if (notif.expireTimeout > 0) {
            return Math.round(Number(notif.expireTimeout) * 1000)
        }
        return notif.urgency === NotificationUrgency.Low ? 4000 : 6000
    }

    function notificationProgress(notif) {
        if (!notif || !notif.hints)
            return -1
        const val = notif.hints["value"]
        if (val === undefined || val === null || val === "")
            return -1
        const num = Number(val)
        if (isNaN(num))
            return -1
        return Math.max(0, Math.min(100, num))
    }

    function setNotifHeight(id, h) {
        const rounded = Math.ceil(h)
        if (rounded <= 0 || notifRoot.notifHeights[id] === rounded)
            return
        notifRoot.notifHeights[id] = rounded
        notifRoot.notifLayoutVersion += 1
    }

    function notifTopMargin(notifId, targetScreen, _ver, osdVis, osdH, osdScr, mediaVis, mediaScr, _count) {
        let y = 10
        if (osdVis && (!targetScreen || !osdScr || osdScr === targetScreen))
            y += osdH + 10
        if (mediaVis && (!targetScreen || !mediaScr || mediaScr === targetScreen))
            y += 92 + 10
        const list = notifServer.trackedNotifications.values
        for (let i = 0; i < list.length; i++) {
            const n = list[i]
            if (!n)
                continue
            if (n.id === notifId)
                break
            const nScr = notifRoot.notifScreens[n.id]
            if (targetScreen && nScr && nScr !== targetScreen)
                continue
            y += (notifRoot.notifHeights[n.id] || 96) + 10
        }
        return y
    }

    function isPlayerFocused(player) {
        const top = Hyprland.activeToplevel
        if (!top || !player)
            return false

        const ipc = top.lastIpcObject || ({})
        const activePid = Number(ipc.pid || 0)

        const pidMatch = (player.dbusName || "").match(/\.instance(\d+)$/)
        if (pidMatch && activePid > 0 && Number(pidMatch[1]) === activePid)
            return true

        const rawClasses = [
            (top.wayland && top.wayland.appId ? top.wayland.appId : "").toLowerCase(),
            (ipc["class"] || "").toLowerCase(),
            (ipc.initialClass || "").toLowerCase()
        ]
        const activeClasses = rawClasses.filter(s => s.length > 0)
        if (activeClasses.length === 0)
            return false

        const baseDbus = (player.dbusName || "")
            .replace(/^org\.mpris\.MediaPlayer2\./, "")
            .replace(/\.instance\d+$/, "")
            .toLowerCase()

        const candidates = [
            (player.desktopEntry || "").toLowerCase(),
            (player.identity || "").toLowerCase(),
            baseDbus
        ].filter(s => s.length > 0)

        for (let i = 0; i < candidates.length; i++) {
            const c = candidates[i]
            for (let j = 0; j < activeClasses.length; j++) {
                const cls = activeClasses[j]
                if (cls === c || cls.endsWith("." + c) || (c.length >= 5 && cls.indexOf(c) !== -1))
                    return true
            }
        }

        return false
    }

    function maybeShowMediaToast(player) {
        if (!player || isPlayerFocused(player))
            return
        if (shell.dndEnabled || shell.activePopup === "control-center" || shell.activePopup === "media")
            return

        const title = (player.trackTitle || "").trim()
        if (!title)
            return

        const artist = (player.trackArtist || "").trim()
        notifRoot.mediaToastPlayer = player
        notifRoot.mediaToastScreen = notifRoot.shell.focusedScreen()
        notifRoot.mediaToastTitle = title
        notifRoot.mediaToastSubtitle = artist || player.identity || "Media"
        notifRoot.mediaToastArt = player.trackArtUrl || ""
        notifRoot.mediaToastVisible = true
        mediaToastTimer.restart()
    }

    function handleIncomingNotification(notif) {
        if (!notif)
            return

        const syncKey = (notif.hints && notif.hints["x-canonical-private-synchronous"])
            ? String(notif.hints["x-canonical-private-synchronous"])
            : ""

        if (syncKey.length > 0
                && notif.urgency !== NotificationUrgency.Critical
                && (!notif.actions || notif.actions.length === 0)) {
            const prog = notifRoot.notificationProgress(notif)
            if (syncKey === "brightness" && prog >= 0) {
                shell.brightnessPct = Math.max(5, Math.min(100, Math.round(prog)))
                shell.hasBacklight = true
            }
            if (shell.activePopup === "control-center")
                return

            if (!notifRoot.osdVisible)
                notifRoot.osdScreen = notifRoot.shell.focusedScreen()
            notifRoot.osdTitle = notif.summary || notif.appName || ""
            notifRoot.osdBody = (notif.body || "").trim()
            notifRoot.osdIcon = notifRoot.resolveOsdIcon(notif)
            notifRoot.osdIconTint = notifRoot.isSymbolicIconSource(notifRoot.osdIcon)
            notifRoot.osdProgress = prog
            notifRoot.osdVisible = true

            const timeoutMs = notifRoot.notificationTimeoutMs(notif)
            const clampedMs = timeoutMs > 0 ? Math.min(6000, Math.max(1000, timeoutMs)) : 2000
            osdTimer.interval = clampedMs
            osdTimer.restart()
            return
        }

        // Record regular notifications into Notification Center history
        shell.pushHistory({
            summary: notif.summary || notif.appName || "Notification",
            body: (notif.body || "").trim(),
            appName: (notif.appName || "").trim(),
            icon: notifRoot.resolveNotificationIcon(notif),
            time: Qt.formatTime(shell.now, "HH:mm")
        })

        // Respect Do Not Disturb (except critical) and avoid overlapping an open Control Center
        if (notif.urgency !== NotificationUrgency.Critical) {
            if (shell.dndEnabled || shell.activePopup === "control-center")
                return
        }

        const id = notif.id
        notifRoot.notifScreens[id] = notifRoot.shell.focusedScreen()
        notif.closed.connect(() => {
            delete notifRoot.notifHeights[id]
            delete notifRoot.notifScreens[id]
            notifRoot.notifLayoutVersion += 1
        })
        notif.tracked = true

        const active = notifServer.trackedNotifications.values.slice()
        let excess = active.length - 5
        if (excess > 0) {
            for (let i = 0; i < active.length && excess > 0; i++) {
                const candidate = active[i]
                if (candidate && candidate.id !== notif.id && candidate.urgency !== NotificationUrgency.Critical) {
                    candidate.expire()
                    excess--
                }
            }
        }
    }

    onOsdVisibleChanged: {
        if (!osdVisible)
            osdHovered = false
    }

    onMediaToastVisibleChanged: {
        if (!mediaToastVisible) {
            mediaToastHovered = false
            mediaToastArt = ""
            mediaToastPlayer = null
        }
    }

    Connections {
        target: notifRoot.shell
        function onActivePopupChanged() {
            if (notifRoot.shell.activePopup === "control-center") {
                osdTimer.stop()
                notifRoot.osdVisible = false
                mediaToastTimer.stop()
                notifRoot.mediaToastVisible = false
                // Non-critical notifications are already recorded in Control Center history;
                // expire active toasts so they do not re-appear when Control Center closes.
                const list = notifServer.trackedNotifications.values.slice()
                for (let i = 0; i < list.length; i++) {
                    const n = list[i]
                    if (n && n.urgency !== NotificationUrgency.Critical)
                        n.expire()
                }
            }
        }
    }

    NotificationServer {
        id: notifServer

        keepOnReload: true
        persistenceSupported: false
        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: false

        onNotification: notif => notifRoot.handleIncomingNotification(notif)
    }

    Timer {
        interval: 1500
        running: true
        repeat: false
        onTriggered: notifRoot.mprisReady = true
    }

    Timer {
        id: mediaToastTimer
        interval: 4500
        repeat: false
        onTriggered: {
            if (!notifRoot.mediaToastHovered)
                notifRoot.mediaToastVisible = false
        }
    }

    Timer {
        id: osdTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (!notifRoot.osdHovered)
                notifRoot.osdVisible = false
        }
    }

    Instantiator {
        model: Mpris.players

        delegate: QtObject {
            required property var modelData
            readonly property bool ignored: !modelData || modelData.dbusName === "org.mpris.MediaPlayer2.playerctld"
            property bool wasPlaying: false
            property string lastTrackKey: ""
            property bool initialized: false

            function checkNotify() {
                if (ignored)
                    return

                const playing = !!modelData.isPlaying
                const title = (modelData.trackTitle || "").trim()
                const artist = (modelData.trackArtist || "").trim()
                const key = title + "\u001f" + artist

                if (!initialized) {
                    initialized = true
                    if (!notifRoot.mprisReady) {
                        wasPlaying = playing
                        lastTrackKey = key
                        return
                    }
                }

                if (!playing) {
                    wasPlaying = false
                    return
                }

                if (!title)
                    return

                const trackChanged = key !== lastTrackKey
                const resumed = !wasPlaying
                wasPlaying = true
                lastTrackKey = key

                if (!trackChanged && !resumed)
                    return

                notifRoot.maybeShowMediaToast(modelData)
            }

            Component.onCompleted: checkNotify()
            Component.onDestruction: {
                if (notifRoot.mediaToastPlayer === modelData) {
                    mediaToastTimer.stop()
                    notifRoot.mediaToastVisible = false
                    notifRoot.mediaToastPlayer = null
                }
            }

            property Connections mprisConn: Connections {
                target: modelData
                function onIsPlayingChanged() { checkNotify() }
                function onTrackTitleChanged() { checkNotify() }
                function onTrackArtistChanged() { checkNotify() }
                function onPostTrackChanged() { checkNotify() }
                function onTrackArtUrlChanged() {
                    if (!ignored && notifRoot.mediaToastVisible && notifRoot.mediaToastPlayer === modelData)
                        notifRoot.mediaToastArt = modelData.trackArtUrl || ""
                }
            }
        }
    }

    // 0. Persistent in-place OSD PanelWindow (brightness / volume / mic / power profile)
    LazyLoader {
        active: notifRoot.osdVisible && notifRoot.shell.activePopup !== "control-center"

        PanelWindow {
            id: osdWindow

            screen: notifRoot.osdScreen || notifRoot.shell.focusedScreen()

            anchors {
                top: true
                right: true
            }

            margins {
                top: 10
                right: 16
            }

            implicitWidth: 430
            implicitHeight: osdContent.implicitHeight + 32
            onImplicitHeightChanged: notifRoot.osdHeight = implicitHeight
            Component.onCompleted: notifRoot.osdHeight = implicitHeight

            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: notifRoot.shell.radiusCard
                color: notifRoot.shell.colGlass

                HyprBorder {
                    shell: notifRoot.shell
                    radius: notifRoot.shell.radiusCard
                }

                HoverHandler {
                    onHoveredChanged: {
                        notifRoot.osdHovered = hovered
                        if (hovered) {
                            osdTimer.stop()
                        } else if (notifRoot.osdVisible) {
                            osdTimer.restart()
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        osdTimer.stop()
                        notifRoot.osdVisible = false
                    }
                }

                RowLayout {
                    id: osdContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 14

                    Item {
                        visible: notifRoot.osdIcon.length > 0 && osdImg.status !== Image.Error
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: osdImg
                            anchors.fill: parent
                            source: notifRoot.osdIcon
                            sourceSize.width: 64
                            sourceSize.height: 64
                            fillMode: Image.PreserveAspectFit
                            asynchronous: false
                            smooth: true
                            visible: !notifRoot.osdIconTint
                        }

                        MultiEffect {
                            anchors.fill: osdImg
                            source: osdImg
                            visible: notifRoot.osdIconTint && osdImg.status === Image.Ready
                            brightness: 1.0
                            colorization: 1.0
                            colorizationColor: notifRoot.shell.colPrimary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                Layout.fillWidth: true
                                text: notifRoot.osdTitle
                                color: notifRoot.shell.colText
                                font.family: notifRoot.shell.fontSans
                                font.pixelSize: 16
                                font.bold: true
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                visible: notifRoot.osdBody.length > 0
                                text: notifRoot.osdBody
                                color: notifRoot.shell.colMuted
                                font.family: notifRoot.shell.fontMono
                                font.pixelSize: 15
                                textFormat: Text.PlainText
                            }
                        }

                        Rectangle {
                            visible: notifRoot.osdProgress >= 0
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            implicitHeight: 8
                            radius: 4
                            color: Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.60)
                            clip: true

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: parent.width * (Math.max(0, notifRoot.osdProgress) / 100.0)
                                radius: 4
                                color: notifRoot.shell.colPrimary
                            }
                        }
                    }
                }
            }
        }
    }

    // 1. Native MPRIS media toast PanelWindow
    LazyLoader {
        active: notifRoot.mediaToastVisible
            && notifRoot.shell.activePopup !== "control-center"
            && notifRoot.shell.activePopup !== "media"

        PanelWindow {
            id: mediaWindow

            screen: notifRoot.mediaToastScreen || notifRoot.shell.focusedScreen()

            anchors {
                top: true
                right: true
            }

            margins {
                top: 10 + ((notifRoot.osdVisible && (!notifRoot.osdScreen || notifRoot.osdScreen === mediaWindow.screen)) ? notifRoot.osdHeight + 10 : 0)
                right: 16
            }

            implicitWidth: 430
            implicitHeight: 92
            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: notifRoot.shell.radiusCard
                color: notifRoot.shell.colGlass

                HyprBorder {
                    shell: notifRoot.shell
                    radius: notifRoot.shell.radiusCard
                }

                HoverHandler {
                    onHoveredChanged: {
                        notifRoot.mediaToastHovered = hovered
                        if (hovered) {
                            mediaToastTimer.stop()
                        } else if (notifRoot.mediaToastVisible) {
                            mediaToastTimer.restart()
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        mediaToastTimer.stop()
                        notifRoot.mediaToastVisible = false
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 14

                    Rectangle {
                        Layout.preferredWidth: 60
                        Layout.preferredHeight: 60
                        radius: 8
                        color: Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.85)
                        clip: true

                        Image {
                            id: coverImg
                            anchors.fill: parent
                            source: notifRoot.mediaToastVisible ? notifRoot.mediaToastArt : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: coverImg.status !== Image.Ready
                            text: "󰎈"
                            color: notifRoot.shell.colPrimary
                            font.family: notifRoot.shell.fontMono
                            font.pixelSize: 28
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: notifRoot.mediaToastTitle
                            color: notifRoot.shell.colText
                            font.family: notifRoot.shell.fontSans
                            font.pixelSize: 16
                            font.bold: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: notifRoot.mediaToastSubtitle
                            color: notifRoot.shell.colMuted
                            font.family: notifRoot.shell.fontSans
                            font.pixelSize: 14
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    RowLayout {
                        spacing: 4
                        visible: notifRoot.mediaToastPlayer !== null

                        Rectangle {
                            visible: !!(notifRoot.mediaToastPlayer && notifRoot.mediaToastPlayer.canGoPrevious)
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 7
                            color: prevArea.containsMouse
                                ? Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.9)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰒮"
                                color: notifRoot.shell.colText
                                font.family: notifRoot.shell.fontMono
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: prevArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (notifRoot.mediaToastPlayer)
                                        notifRoot.mediaToastPlayer.previous()
                                    mediaToastTimer.restart()
                                }
                            }
                        }

                        Rectangle {
                            visible: !!(notifRoot.mediaToastPlayer && notifRoot.mediaToastPlayer.canTogglePlaying)
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 7
                            color: playArea.containsMouse
                                ? Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.9)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: (notifRoot.mediaToastPlayer && notifRoot.mediaToastPlayer.isPlaying) ? "󰏤" : "󰐊"
                                color: notifRoot.shell.colPrimary
                                font.family: notifRoot.shell.fontMono
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: playArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (notifRoot.mediaToastPlayer)
                                        notifRoot.mediaToastPlayer.togglePlaying()
                                    mediaToastTimer.restart()
                                }
                            }
                        }

                        Rectangle {
                            visible: !!(notifRoot.mediaToastPlayer && notifRoot.mediaToastPlayer.canGoNext)
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 7
                            color: nextArea.containsMouse
                                ? Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.9)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰒭"
                                color: notifRoot.shell.colText
                                font.family: notifRoot.shell.fontMono
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: nextArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (notifRoot.mediaToastPlayer)
                                        notifRoot.mediaToastPlayer.next()
                                    mediaToastTimer.restart()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. XDG Desktop Notifications (one PanelWindow per notification for native Hyprland fade+blur)
    Variants {
        model: notifRoot.shell.activePopup === "control-center" ? [] : notifServer.trackedNotifications.values

        PanelWindow {
            id: notifWindow

            required property var modelData
            readonly property string iconSource: notifRoot.resolveNotificationIcon(modelData)
            readonly property real progressVal: notifRoot.notificationProgress(modelData)
            readonly property int timeoutMs: notifRoot.notificationTimeoutMs(modelData)
            readonly property int notifId: modelData ? modelData.id : -1
            property int cachedNotifId: -1
            readonly property bool isCritical: !!(modelData && modelData.urgency === NotificationUrgency.Critical)
            readonly property bool isLow: !!(modelData && modelData.urgency === NotificationUrgency.Low)
            readonly property string cleanAppName: {
                if (!modelData)
                    return ""
                const name = (modelData.appName || "").trim()
                if (!name || name === "notify-send" || name.toLowerCase() === (modelData.summary || "").trim().toLowerCase())
                    return ""
                return name
            }

            screen: (notifId >= 0 && notifRoot.notifScreens[notifId]) ? notifRoot.notifScreens[notifId] : notifRoot.shell.focusedScreen()

            anchors {
                top: true
                right: true
            }

            margins {
                top: notifRoot.notifTopMargin(
                    notifId,
                    notifWindow.screen,
                    notifRoot.notifLayoutVersion,
                    notifRoot.osdVisible,
                    notifRoot.osdHeight,
                    notifRoot.osdScreen,
                    notifRoot.mediaToastVisible && notifRoot.shell.activePopup !== "media",
                    notifRoot.mediaToastScreen,
                    notifServer.trackedNotifications.values.length
                )
                right: 16
            }

            implicitWidth: 430
            implicitHeight: cardContent.implicitHeight + 32
            onImplicitHeightChanged: if (notifId >= 0) notifRoot.setNotifHeight(notifId, implicitHeight)
            Component.onCompleted: {
                if (notifId >= 0) {
                    cachedNotifId = notifId
                    if (!notifRoot.notifScreens[notifId] && notifWindow.screen)
                        notifRoot.notifScreens[notifId] = notifWindow.screen
                    notifRoot.setNotifHeight(notifId, implicitHeight)
                }
            }
            Component.onDestruction: {
                const cleanupId = cachedNotifId >= 0 ? cachedNotifId : notifId
                if (cleanupId >= 0) {
                    delete notifRoot.notifHeights[cleanupId]
                    if (notifRoot.shell.activePopup !== "control-center")
                        delete notifRoot.notifScreens[cleanupId]
                }
                notifRoot.notifLayoutVersion += 1
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: notifRoot.shell.radiusCard
                color: notifRoot.shell.colGlass

                HyprBorder {
                    shell: notifRoot.shell
                    radius: notifRoot.shell.radiusCard
                    solid: notifWindow.isCritical || notifWindow.isLow
                    solidColor: notifWindow.isCritical
                        ? notifRoot.shell.colError
                        : Qt.rgba(notifRoot.shell.colOutline.r, notifRoot.shell.colOutline.g, notifRoot.shell.colOutline.b, 0.667)
                }

                HoverHandler {
                    id: notifHover
                    onHoveredChanged: {
                        if (hovered) {
                            expireTimer.stop()
                        } else if (notifWindow.timeoutMs > 0) {
                            expireTimer.restart()
                        }
                    }
                }

                Timer {
                    id: expireTimer
                    interval: Math.max(100, notifWindow.timeoutMs)
                    running: notifWindow.timeoutMs > 0
                    repeat: false
                    onTriggered: {
                        if (!notifHover.hovered && notifWindow.modelData)
                            notifWindow.modelData.expire()
                    }
                }

                Connections {
                    target: notifWindow.modelData
                    function onSummaryChanged() {
                        if (notifWindow.timeoutMs > 0 && !notifHover.hovered)
                            expireTimer.restart()
                    }
                    function onBodyChanged() {
                        if (notifWindow.timeoutMs > 0 && !notifHover.hovered)
                            expireTimer.restart()
                    }
                    function onHintsChanged() {
                        if (notifWindow.timeoutMs > 0 && !notifHover.hovered)
                            expireTimer.restart()
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        expireTimer.stop()
                        if (notifWindow.modelData)
                            notifWindow.modelData.dismiss()
                    }
                }

                ColumnLayout {
                    id: cardContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        Item {
                            readonly property bool tintIcon: notifRoot.isSymbolicIconSource(notifWindow.iconSource)
                            visible: notifWindow.iconSource.length > 0 && notifImg.status !== Image.Error
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 48
                            Layout.alignment: Qt.AlignVCenter

                            Image {
                                id: notifImg
                                anchors.fill: parent
                                source: notifWindow.iconSource
                                sourceSize.width: 64
                                sourceSize.height: 64
                                fillMode: Image.PreserveAspectFit
                                asynchronous: false
                                smooth: true
                                visible: !parent.tintIcon
                            }

                            MultiEffect {
                                anchors.fill: notifImg
                                source: notifImg
                                visible: parent.tintIcon && notifImg.status === Image.Ready
                                brightness: 1.0
                                colorization: 1.0
                                colorizationColor: notifWindow.isCritical ? notifRoot.shell.colError : notifRoot.shell.colPrimary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    Layout.fillWidth: true
                                    text: notifWindow.modelData ? (notifWindow.modelData.summary || notifWindow.modelData.appName || "Notification") : ""
                                    color: notifWindow.isCritical ? notifRoot.shell.colError : notifRoot.shell.colText
                                    font.family: notifRoot.shell.fontSans
                                    font.pixelSize: 16
                                    font.bold: true
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    visible: notifWindow.cleanAppName.length > 0
                                    text: notifWindow.cleanAppName
                                    color: notifRoot.shell.colMuted
                                    font.family: notifRoot.shell.fontSans
                                    font.pixelSize: 12
                                    textFormat: Text.PlainText
                                }
                            }

                            Text {
                                readonly property bool hasDefaultAction: (notifWindow.modelData && notifWindow.modelData.actions ? notifWindow.modelData.actions : []).some(a => a && a.identifier === "default")
                                readonly property string cleanBody: {
                                    let b = String(notifWindow.modelData ? (notifWindow.modelData.body || "") : "").trim()
                                    if (hasDefaultAction)
                                        b = b.replace(/(?:^|\n)\s*click to focus\.?\s*$/i, "").trim()
                                    return b
                                }
                                visible: cleanBody.length > 0
                                Layout.fillWidth: true
                                text: cleanBody
                                color: notifRoot.shell.colMuted
                                font.family: notifRoot.shell.fontSans
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                visible: notifWindow.progressVal >= 0
                                Layout.fillWidth: true
                                Layout.topMargin: 3
                                implicitHeight: 8
                                radius: 4
                                color: Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.60)
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: parent.width * (Math.max(0, notifWindow.progressVal) / 100.0)
                                    radius: 4
                                    color: notifRoot.shell.colPrimary
                                }
                            }
                        }
                    }

                    Flow {
                        visible: !!(notifWindow.modelData && notifWindow.modelData.actions && notifWindow.modelData.actions.length > 0)
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: (notifWindow.modelData && notifWindow.modelData.actions) ? notifWindow.modelData.actions : []

                            delegate: Rectangle {
                                required property var modelData
                                readonly property string labelText: {
                                    const t = String(modelData.text || "").trim()
                                    if (t.length > 0)
                                        return t
                                    return modelData.identifier === "default" ? "Click to focus" : String(modelData.identifier || "Action")
                                }
                                radius: 7
                                color: actionArea.containsMouse
                                    ? notifRoot.shell.colPrimary
                                    : Qt.rgba(notifRoot.shell.colContainerHigh.r, notifRoot.shell.colContainerHigh.g, notifRoot.shell.colContainerHigh.b, 0.90)
                                width: Math.max(72, actionText.implicitWidth + 24)
                                height: Math.max(28, actionText.implicitHeight + 12)
                                implicitWidth: width
                                implicitHeight: height

                                Text {
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: parent.labelText
                                    color: actionArea.containsMouse ? notifRoot.shell.colOnPrimary : notifRoot.shell.colText
                                    font.family: notifRoot.shell.fontSans
                                    font.pixelSize: 13
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: actionArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        modelData.invoke()
                                        if (modelData.identifier === "default")
                                            notifRoot.focusNotificationApp(notifWindow.modelData)
                                        const isResident = !!(notifWindow.modelData && notifWindow.modelData.hints && notifWindow.modelData.hints["resident"])
                                        if (notifWindow.modelData && !isResident)
                                            notifWindow.modelData.dismiss()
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
