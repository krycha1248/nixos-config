import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Wayland

ShellRoot {
    id: shell

    property date now: new Date()
    property var palette: ({})
    property var wallpapers: []
    property bool topBright: false
    property bool pickerOpen: false

    // Native MPRIS media toast state (suppressed when player window is focused)
    property bool mprisReady: false
    property bool mediaToastVisible: false
    property bool mediaToastHovered: false
    property var mediaToastPlayer: null
    property string mediaToastTitle: ""
    property string mediaToastSubtitle: ""
    property string mediaToastArt: ""

    // Persistent in-place OSD card (volume / brightness / mic / power profile)
    property bool osdVisible: false
    property bool osdHovered: false
    property string osdTitle: ""
    property string osdBody: ""
    property string osdIcon: ""
    property bool osdIconTint: false
    property real osdProgress: -1
    property int osdHeight: 84

    // Per-notification height cache for independent PanelWindow stacking
    property var notifHeights: ({})
    property int notifLayoutVersion: 0

    // Desktop clock colors (adapt to brightness directly behind the clock)
    property color clockColor: topBright
        ? (palette.on_surface_light || "#1a1c19")
        : (palette.on_surface_dark || "#cdd6f4")

    property color dateColor: topBright
        ? (palette.on_surface_variant_light || "#42493f")
        : (palette.on_surface_variant_dark || "#a6adc8")

    property color shadowColor: topBright
        ? Qt.rgba(1, 1, 1, 0.45)
        : Qt.rgba(0, 0, 0, 0.45)

    // UI colors (follow system light/dark Material You theme from matugen)
    property color colSurface: palette.surface || "#181825"
    property color colContainer: palette.surface_container || "#1e1e2e"
    property color colContainerHigh: palette.surface_container_high || "#313244"
    property color colPrimary: palette.primary || "#89b4fa"
    property color colOnPrimary: palette.on_primary || "#11111b"
    property color colPrimaryContainer: palette.primary_container || "#384379"
    property color colText: palette.on_surface || "#cdd6f4"
    property color colMuted: palette.on_surface_variant || "#a6adc8"
    property color colOutline: palette.outline_variant || "#45475a"
    property color colError: palette.error || "#f38ba8"

    function applyWallpaper(path) {
        if (!path)
            return
        shell.pickerOpen = false
        Quickshell.execDetached(["set-wallpaper", path])
    }

    function focusedScreen() {
        const mon = Hyprland.focusedMonitor
        if (mon && mon.name) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === mon.name)
                    return Quickshell.screens[i]
            }
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    }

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
                return "file://" + icon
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
            // Quickshell documents seconds (real), while some D-Bus clients/versions pass ms;
            // treat values > 60 as milliseconds so e.g. 1500ms never becomes 1500s.
            const raw = Number(notif.expireTimeout)
            return raw > 60 ? Math.round(raw) : Math.round(raw * 1000)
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
        if (rounded <= 0 || shell.notifHeights[id] === rounded)
            return
        shell.notifHeights[id] = rounded
        shell.notifLayoutVersion += 1
    }

    function notifTopMargin(notifId, _ver, osdVis, osdH, mediaVis, _count) {
        let y = 12
        if (osdVis)
            y += osdH + 10
        if (mediaVis)
            y += 92 + 10
        const list = notifServer.trackedNotifications.values
        for (let i = 0; i < list.length; i++) {
            const n = list[i]
            if (!n)
                continue
            if (n.id === notifId)
                break
            y += (shell.notifHeights[n.id] || 96) + 10
        }
        return y
    }

    function handleIncomingNotification(notif) {
        if (!notif)
            return

        // Handle synchronous OSD notifications (volume / brightness / mic / power profile)
        // in place on a single persistent card to avoid any flicker or layout jump.
        const syncKey = (notif.hints && notif.hints["x-canonical-private-synchronous"])
            ? String(notif.hints["x-canonical-private-synchronous"])
            : ""

        if (syncKey.length > 0
                && notif.urgency !== NotificationUrgency.Critical
                && (!notif.actions || notif.actions.length === 0)) {
            shell.osdTitle = notif.summary || notif.appName || ""
            shell.osdBody = (notif.body || "").trim()
            shell.osdIcon = shell.resolveOsdIcon(notif)
            shell.osdIconTint = shell.isSymbolicIconSource(shell.osdIcon)
            shell.osdProgress = shell.notificationProgress(notif)
            shell.osdVisible = true

            const timeoutMs = shell.notificationTimeoutMs(notif)
            const clampedMs = timeoutMs > 0 ? Math.min(6000, Math.max(1000, timeoutMs)) : 2000
            osdTimer.interval = clampedMs
            osdTimer.restart()
            return
        }

        notif.tracked = true

        // Keep at most 5 active notifications on screen (expire oldest non-critical first)
        const active = notifServer.trackedNotifications.values
        if (active.length > 5) {
            for (let i = 0; i < active.length && notifServer.trackedNotifications.values.length > 5; i++) {
                const candidate = active[i]
                if (candidate && candidate.id !== notif.id && candidate.urgency !== NotificationUrgency.Critical)
                    candidate.expire()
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

        onNotification: notif => shell.handleIncomingNotification(notif)
    }

    function isPlayerFocused(player) {
        const top = Hyprland.activeToplevel
        if (!top || !player)
            return false

        const ipc = top.lastIpcObject || ({})
        const activePid = Number(ipc.pid || 0)

        // 1. Exact PID match from MPRIS bus name (e.g. chromium.instance5268, firefox.instance1234)
        const pidMatch = (player.dbusName || "").match(/\.instance(\d+)$/)
        if (pidMatch && activePid > 0 && Number(pidMatch[1]) === activePid)
            return true

        // 2. Match against Wayland appId / Hyprland class & initialClass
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

        const title = (player.trackTitle || "").trim()
        if (!title)
            return

        const artist = (player.trackArtist || "").trim()
        shell.mediaToastPlayer = player
        shell.mediaToastTitle = title
        shell.mediaToastSubtitle = artist || player.identity || "Media"
        shell.mediaToastArt = player.trackArtUrl || ""
        shell.mediaToastVisible = true
        mediaToastTimer.restart()
    }

    Component.onCompleted: {
        Hyprland.refreshToplevels()
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            Hyprland.refreshToplevels()
        }
    }

    Timer {
        interval: 1500
        running: true
        repeat: false
        onTriggered: shell.mprisReady = true
    }

    onOsdVisibleChanged: {
        if (!osdVisible)
            osdHovered = false
    }

    onMediaToastVisibleChanged: {
        if (!mediaToastVisible) {
            mediaToastHovered = false
            mediaToastArt = ""
        }
    }

    Timer {
        id: mediaToastTimer
        interval: 4500
        repeat: false
        onTriggered: {
            if (!shell.mediaToastHovered)
                shell.mediaToastVisible = false
        }
    }

    Timer {
        id: osdTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (!shell.osdHovered)
                shell.osdVisible = false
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
                    if (!shell.mprisReady) {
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

                shell.maybeShowMediaToast(modelData)
            }

            Component.onCompleted: checkNotify()

            property Connections mprisConn: Connections {
                target: modelData
                function onIsPlayingChanged() { checkNotify() }
                function onTrackTitleChanged() { checkNotify() }
                function onTrackArtistChanged() { checkNotify() }
                function onPostTrackChanged() { checkNotify() }
                function onTrackArtUrlChanged() {
                    if (!ignored && shell.mediaToastVisible && shell.mediaToastPlayer === modelData) {
                        shell.mediaToastArt = modelData.trackArtUrl || ""
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "shell"

        function togglePicker(): void {
            if (!shell.pickerOpen) {
                themeFile.reload()
                listFile.reload()
            }
            shell.pickerOpen = !shell.pickerOpen
        }

        function reloadTheme(): void {
            themeFile.reload()
            modeFile.reload()
        }
    }

    FileView {
        id: themeFile

        path: Quickshell.env("HOME") + "/.cache/matugen/quickshell.json"
        watchChanges: true

        function loadPalette() {
            try {
                const parsed = JSON.parse(themeFile.text())
                if (parsed)
                    shell.palette = parsed
            } catch (e) {}
        }

        onLoaded: loadPalette()
        onFileChanged: reload()
    }

    FileView {
        id: modeFile

        path: Quickshell.env("HOME") + "/.cache/matugen/quickshell-mode.json"
        watchChanges: true

        function loadMode() {
            try {
                const parsed = JSON.parse(modeFile.text())
                if (parsed && typeof parsed.top_bright === "boolean")
                    shell.topBright = parsed.top_bright
            } catch (e) {}
        }

        onLoaded: loadMode()
        onFileChanged: reload()
    }

    FileView {
        id: listFile

        path: Quickshell.env("HOME") + "/.cache/matugen/wallpapers.json"

        onLoaded: {
            try {
                const parsed = JSON.parse(listFile.text())
                if (Array.isArray(parsed))
                    shell.wallpapers = parsed
            } catch (e) {}
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: shell.now = new Date()
    }

    // Desktop clock on all screens
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: root

            required property var modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"

            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.namespace: "quickshell-clock"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Text {
                id: clock

                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: root.height * 0.14
                }

                text: Qt.formatTime(shell.now, "HH:mm:ss")

                color: shell.clockColor
                style: Text.Raised
                styleColor: shell.shadowColor

                font {
                    family: "CodeNewRoman Nerd Font Mono"
                    pixelSize: root.height * 0.11
                    weight: Font.Normal
                }

                Text {
                    id: date

                    anchors {
                        top: parent.bottom
                        horizontalCenter: parent.horizontalCenter
                        topMargin: root.height * 0.01
                    }

                    text: Qt.formatDate(shell.now, "dddd, d MMMM")

                    color: shell.dateColor
                    style: Text.Raised
                    styleColor: shell.shadowColor

                    font {
                        family: "Inter"
                        pixelSize: root.height * 0.027
                        weight: Font.Normal
                    }
                }
            }
        }
    }

    // On-demand wallpaper picker overlay (SUPER + W)
    LazyLoader {
        active: shell.pickerOpen

        PanelWindow {
            id: overlay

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
                onClicked: shell.pickerOpen = false
            }

            Rectangle {
                id: panel

                width: Math.min(overlay.width - 80, 940)
                height: Math.min(overlay.height - 80, 640)
                anchors.centerIn: parent

                radius: 16
                color: shell.colSurface
                border.color: shell.colPrimary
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
                            color: shell.colText
                            font.family: "Inter"
                            font.pixelSize: 18
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "← ↑ ↓ →  •  Enter  •  Esc"
                            color: shell.colMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            visible: shell.wallpapers.length === 0
                            text: "No wallpapers found in ~/Pictures/Wallpapers or ~/.config/wallpapers"
                            color: shell.colMuted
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

                            model: shell.wallpapers

                            function selectActive() {
                                const activeIdx = shell.wallpapers.findIndex(w => w.current)
                                if (activeIdx >= 0)
                                    currentIndex = activeIdx
                            }

                            Component.onCompleted: {
                                selectActive()
                                forceActiveFocus()
                            }

                            onModelChanged: selectActive()

                            Keys.onEscapePressed: shell.pickerOpen = false
                            Keys.onReturnPressed: {
                                if (currentIndex >= 0 && currentIndex < shell.wallpapers.length)
                                    shell.applyWallpaper(shell.wallpapers[currentIndex].path)
                            }
                            Keys.onEnterPressed: {
                                if (currentIndex >= 0 && currentIndex < shell.wallpapers.length)
                                    shell.applyWallpaper(shell.wallpapers[currentIndex].path)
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
                                    color: isSelected ? shell.colContainerHigh : shell.colContainer
                                    border.color: isSelected ? shell.colPrimary : shell.colOutline
                                    border.width: isSelected ? 2 : 1

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: 6
                                            color: shell.colSurface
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
                                                color: shell.colPrimary
                                                implicitWidth: activeLabel.implicitWidth + 12
                                                implicitHeight: activeLabel.implicitHeight + 4

                                                Text {
                                                    id: activeLabel
                                                    anchors.centerIn: parent
                                                    text: "Active"
                                                    color: shell.colOnPrimary
                                                    font.family: "Inter"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: isSelected ? shell.colPrimary : shell.colText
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
                                        onClicked: shell.applyWallpaper(modelData.path)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 0. Persistent in-place OSD PanelWindow (brightness / volume / mic / power profile)
    // Each card uses its own PanelWindow so Hyprland fades surface + blur together smoothly.
    LazyLoader {
        active: shell.osdVisible

        PanelWindow {
            id: osdWindow

            screen: shell.focusedScreen()

            anchors {
                top: true
                right: true
            }

            margins {
                top: 12
                right: 16
            }

            implicitWidth: 430
            implicitHeight: osdContent.implicitHeight + 32
            onImplicitHeightChanged: shell.osdHeight = implicitHeight
            Component.onCompleted: shell.osdHeight = implicitHeight

            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                radius: 12
                color: Qt.rgba(shell.colContainer.r, shell.colContainer.g, shell.colContainer.b, 0.65)
                border.color: Qt.rgba(shell.colPrimary.r, shell.colPrimary.g, shell.colPrimary.b, 0.85)
                border.width: 2

                HoverHandler {
                    onHoveredChanged: {
                        shell.osdHovered = hovered
                        if (hovered) {
                            osdTimer.stop()
                        } else if (shell.osdVisible) {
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
                        shell.osdVisible = false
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
                        visible: shell.osdIcon.length > 0 && osdImg.status !== Image.Error
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: osdImg
                            anchors.fill: parent
                            source: shell.osdIcon
                            sourceSize.width: 64
                            sourceSize.height: 64
                            fillMode: Image.PreserveAspectFit
                            asynchronous: false
                            smooth: true
                            visible: !shell.osdIconTint
                        }

                        MultiEffect {
                            anchors.fill: osdImg
                            source: osdImg
                            visible: shell.osdIconTint && osdImg.status === Image.Ready
                            brightness: 1.0
                            colorization: 1.0
                            colorizationColor: shell.colPrimary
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
                                text: shell.osdTitle
                                color: shell.colText
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 16
                                font.bold: true
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                visible: shell.osdBody.length > 0
                                text: shell.osdBody
                                color: shell.colMuted
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 15
                                textFormat: Text.PlainText
                            }
                        }

                        Rectangle {
                            visible: shell.osdProgress >= 0
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            implicitHeight: 8
                            radius: 4
                            color: Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.60)
                            clip: true

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: parent.width * (Math.max(0, shell.osdProgress) / 100.0)
                                radius: 4
                                color: shell.colPrimary
                            }
                        }
                    }
                }
            }
        }
    }

    // 1. Native MPRIS media toast PanelWindow (hidden when player window is focused)
    LazyLoader {
        active: shell.mediaToastVisible

        PanelWindow {
            id: mediaWindow

            screen: shell.focusedScreen()

            anchors {
                top: true
                right: true
            }

            margins {
                top: 12 + (shell.osdVisible ? shell.osdHeight + 10 : 0)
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
                radius: 12
                color: Qt.rgba(shell.colContainer.r, shell.colContainer.g, shell.colContainer.b, 0.65)
                border.color: Qt.rgba(shell.colPrimary.r, shell.colPrimary.g, shell.colPrimary.b, 0.85)
                border.width: 2

                HoverHandler {
                    onHoveredChanged: {
                        shell.mediaToastHovered = hovered
                        if (hovered) {
                            mediaToastTimer.stop()
                        } else if (shell.mediaToastVisible) {
                            mediaToastTimer.restart()
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        mediaToastTimer.stop()
                        shell.mediaToastVisible = false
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
                        color: Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.85)
                        clip: true

                        Image {
                            id: coverImg
                            anchors.fill: parent
                            source: shell.mediaToastVisible ? shell.mediaToastArt : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: coverImg.status !== Image.Ready
                            text: "󰎈"
                            color: shell.colPrimary
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 28
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: shell.mediaToastTitle
                            color: shell.colText
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 16
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: shell.mediaToastSubtitle
                            color: shell.colMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        spacing: 4
                        visible: shell.mediaToastPlayer !== null

                        Rectangle {
                            visible: shell.mediaToastPlayer && shell.mediaToastPlayer.canGoPrevious
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 7
                            color: prevArea.containsMouse
                                ? Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.9)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰒮"
                                color: shell.colText
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: prevArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (shell.mediaToastPlayer)
                                        shell.mediaToastPlayer.previous()
                                    mediaToastTimer.restart()
                                }
                            }
                        }

                        Rectangle {
                            visible: shell.mediaToastPlayer && shell.mediaToastPlayer.canTogglePlaying
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 7
                            color: playArea.containsMouse
                                ? Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.9)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: (shell.mediaToastPlayer && shell.mediaToastPlayer.isPlaying) ? "󰏤" : "󰐊"
                                color: shell.colPrimary
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: playArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (shell.mediaToastPlayer)
                                        shell.mediaToastPlayer.togglePlaying()
                                    mediaToastTimer.restart()
                                }
                            }
                        }

                        Rectangle {
                            visible: shell.mediaToastPlayer && shell.mediaToastPlayer.canGoNext
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 7
                            color: nextArea.containsMouse
                                ? Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.9)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰒭"
                                color: shell.colText
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: nextArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (shell.mediaToastPlayer)
                                        shell.mediaToastPlayer.next()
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
        model: notifServer.trackedNotifications.values

        PanelWindow {
            id: notifWindow

            required property var modelData
            readonly property string iconSource: shell.resolveNotificationIcon(modelData)
            readonly property real progressVal: shell.notificationProgress(modelData)
            readonly property int timeoutMs: shell.notificationTimeoutMs(modelData)
            readonly property bool isCritical: modelData.urgency === NotificationUrgency.Critical
            readonly property bool isLow: modelData.urgency === NotificationUrgency.Low
            readonly property string cleanAppName: {
                const name = (modelData.appName || "").trim()
                if (!name || name === "notify-send" || name.toLowerCase() === (modelData.summary || "").trim().toLowerCase())
                    return ""
                return name
            }

            screen: shell.focusedScreen()

            anchors {
                top: true
                right: true
            }

            margins {
                top: shell.notifTopMargin(
                    modelData.id,
                    shell.notifLayoutVersion,
                    shell.osdVisible,
                    shell.osdHeight,
                    shell.mediaToastVisible,
                    notifServer.trackedNotifications.values.length
                )
                right: 16
            }

            implicitWidth: 430
            implicitHeight: cardContent.implicitHeight + 32
            onImplicitHeightChanged: shell.setNotifHeight(modelData.id, implicitHeight)
            Component.onCompleted: shell.setNotifHeight(modelData.id, implicitHeight)
            Component.onDestruction: {
                delete shell.notifHeights[modelData.id]
                shell.notifLayoutVersion += 1
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                id: notifCard
                anchors.fill: parent
                radius: 12
                color: Qt.rgba(shell.colContainer.r, shell.colContainer.g, shell.colContainer.b, 0.65)
                border.width: 2
                border.color: notifWindow.isCritical
                    ? shell.colError
                    : notifWindow.isLow
                        ? Qt.rgba(shell.colOutline.r, shell.colOutline.g, shell.colOutline.b, 0.80)
                        : Qt.rgba(shell.colPrimary.r, shell.colPrimary.g, shell.colPrimary.b, 0.85)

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
                            readonly property bool tintIcon: shell.isSymbolicIconSource(notifWindow.iconSource)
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
                                colorizationColor: notifWindow.isCritical ? shell.colError : shell.colPrimary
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
                                    text: notifWindow.modelData.summary || notifWindow.modelData.appName || "Notification"
                                    color: notifWindow.isCritical ? shell.colError : shell.colText
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 16
                                    font.bold: true
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    visible: notifWindow.cleanAppName.length > 0
                                    text: notifWindow.cleanAppName
                                    color: shell.colMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    textFormat: Text.PlainText
                                }
                            }

                            Text {
                                visible: (notifWindow.modelData.body || "").trim().length > 0
                                Layout.fillWidth: true
                                text: (notifWindow.modelData.body || "").trim()
                                color: shell.colMuted
                                font.family: "JetBrainsMono Nerd Font"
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
                                color: Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.60)
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: parent.width * (Math.max(0, notifWindow.progressVal) / 100.0)
                                    radius: 4
                                    color: shell.colPrimary
                                }
                            }
                        }
                    }

                    Flow {
                        visible: notifWindow.modelData.actions && notifWindow.modelData.actions.length > 0
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: notifWindow.modelData.actions

                            delegate: Rectangle {
                                required property var modelData
                                radius: 7
                                color: actionArea.containsMouse
                                    ? shell.colPrimary
                                    : Qt.rgba(shell.colContainerHigh.r, shell.colContainerHigh.g, shell.colContainerHigh.b, 0.90)
                                implicitWidth: actionText.implicitWidth + 18
                                implicitHeight: actionText.implicitHeight + 10

                                Text {
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: modelData.text
                                    color: actionArea.containsMouse ? shell.colOnPrimary : shell.colText
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: actionArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: modelData.invoke()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
