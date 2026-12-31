import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland

ShellRoot {
    id: shell

    property date now: new Date()
    property var palette: ({})
    property var wallpapers: []
    property bool topBright: false
    property string barMode: "dark_transparent" // "light" | "dark_scrim" | "dark_transparent"

    // Popups, Modals & Control Center state
    property string activePopup: "" // "" | "calendar" | "media" | "control-center" | "tray-menu" | "launcher" | "clipboard" | "windows" | "emoji" | "shortcuts" | "power" | "wallpaper"
    property var activePopupScreen: null
    property string ccSection: "" // "" | "network" | "bluetooth" | "audio"
    property var activeTrayMenu: null
    property int trayMenuRightMargin: 16
    property bool nightLightEnabled: (new Date().getHours() >= 21 || new Date().getHours() < 7)
    property int nightLightTemp: 5000
    property bool caffeineEnabled: false
    property bool isRecording: false
    property string recordingPhase: "inactive" // "inactive" | "recording" | "finalizing"
    property int recordingElapsed: 0
    property int brightnessPct: 50
    property bool hasBacklight: false
    property var launcherCounts: ({})
    readonly property string launcherCachePath: {
        const xdg = Quickshell.env("XDG_CACHE_HOME")
        return (xdg && xdg.length > 0 ? xdg : (Quickshell.env("HOME") + "/.cache")) + "/quickshell-launcher"
    }

    // Do Not Disturb & Notification Center history
    property bool dndEnabled: false
    property var notificationHistory: []
    property int unreadNotifications: 0

    // ---------- Shared Typography & Geometry Tokens ----------
    readonly property string fontSans: "Inter"
    readonly property string fontMono: "JetBrainsMono Nerd Font"
    readonly property string fontClock: "CodeNewRoman Nerd Font Mono"
    readonly property string fontEmoji: "Noto Color Emoji"

    readonly property int radiusModal: 16
    readonly property int radiusPanel: 14
    readonly property int radiusCard: 12

    // ---------- Desktop clock colors ----------
    property color clockColor: topBright
        ? (palette.on_surface_light || "#1a1c19")
        : (palette.on_surface_dark || "#cdd6f4")

    property color dateColor: topBright
        ? (palette.on_surface_variant_light || "#42493f")
        : (palette.on_surface_variant_dark || "#a6adc8")

    property color shadowColor: topBright
        ? Qt.rgba(1, 1, 1, 0.45)
        : Qt.rgba(0, 0, 0, 0.45)

    // ---------- Surface / UI Material You colors ----------
    property color colSurface: palette.surface || "#181825"
    property color colSurfaceLowest: palette.surface_container_lowest || palette.surface || "#0d0e13"
    property color colContainerHigh: palette.surface_container_high || "#313244"
    property color colGlass: Qt.rgba(colSurfaceLowest.r, colSurfaceLowest.g, colSurfaceLowest.b, 0.72)
    property color colGlassSubtle: Qt.rgba(colContainerHigh.r, colContainerHigh.g, colContainerHigh.b, 0.26)
    property color colPrimary: palette.primary || "#89b4fa"
    property color colOnPrimary: palette.on_primary || "#11111b"
    property color colSecondary: palette.secondary || "#b4befe"
    property color colTertiary: palette.tertiary || "#f5c2e7"
    property color colText: palette.on_surface || "#cdd6f4"
    property color colMuted: palette.on_surface_variant || "#a6adc8"
    property color colOutline: palette.outline_variant || "#45475a"
    property color colError: palette.error || "#f38ba8"

    // ---------- Adaptive Bar contrast colors (matches 3-tier wallpaper contrast) ----------
    readonly property color _surfLight: palette.surface_light || "#f5f5fa"
    readonly property color _surfDark: palette.surface_dark || "#11111b"

    property color barBg: {
        if (barMode === "light")
            return Qt.rgba(_surfLight.r, _surfLight.g, _surfLight.b, 0.65)
        if (barMode === "dark_scrim")
            return Qt.rgba(_surfDark.r, _surfDark.g, _surfDark.b, 0.55)
        return "transparent"
    }
    property color barFg: barMode === "light"
        ? (palette.on_surface_light || "#1a1c19")
        : (palette.on_surface_dark || "#cdd6f4")
    property color barFgMuted: barMode === "light"
        ? (palette.on_surface_variant_light || "#42493f")
        : (barMode === "dark_transparent"
            ? (palette.outline_dark || "#9399b2")
            : (palette.on_surface_variant_dark || "#a6adc8"))
    property color barPrimary: barMode === "light"
        ? (palette.primary_light || colPrimary)
        : (palette.primary_dark || colPrimary)
    property color barSecondary: barMode === "light"
        ? (palette.secondary_light || colSecondary)
        : (palette.secondary_dark || colSecondary)
    property color barTertiary: barMode === "light"
        ? (palette.tertiary_light || colTertiary)
        : (palette.tertiary_dark || colTertiary)
    property color barError: barMode === "light"
        ? (palette.error_light || colError)
        : (palette.error_dark || colError)
    property color barShadow: barMode === "light"
        ? Qt.rgba(1, 1, 1, 0.45)
        : (barMode === "dark_scrim" ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.45))

    // ---------- Pipewire Audio tracking ----------
    PwObjectTracker {
        objects: {
            const out = []
            if (Pipewire.defaultAudioSink) out.push(Pipewire.defaultAudioSink)
            if (Pipewire.defaultAudioSource) out.push(Pipewire.defaultAudioSource)
            const list = Pipewire.nodes.values
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].audio && !list[i].isStream)
                    out.push(list[i])
            }
            return out
        }
    }

    readonly property real speakerVolume: (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio)
        ? Math.max(0, Math.min(1.5, Pipewire.defaultAudioSink.audio.volume || 0))
        : 0
    readonly property bool speakerMuted: !!(Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted)
    readonly property string speakerIcon: {
        if (speakerMuted || speakerVolume <= 0.001)
            return "󰖁"
        const desc = (Pipewire.defaultAudioSink ? (Pipewire.defaultAudioSink.description || Pipewire.defaultAudioSink.name || "") : "").toLowerCase()
        if (desc.indexOf("headset") !== -1 || desc.indexOf("hands-free") !== -1 || desc.indexOf("liberty") !== -1)
            return "󰋎"
        if (desc.indexOf("headphone") !== -1)
            return ""
        if (speakerVolume <= 0.33)
            return ""
        if (speakerVolume <= 0.66)
            return ""
        return ""
    }
    readonly property string speakerSummary: speakerMuted
        ? "󰖁  Muted"
        : (speakerIcon + "  " + Math.round(speakerVolume * 100) + "%")

    readonly property real micVolume: (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio)
        ? Math.max(0, Math.min(1.5, Pipewire.defaultAudioSource.audio.volume || 0))
        : 0
    readonly property bool micMuted: !!(Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio && Pipewire.defaultAudioSource.audio.muted)
    readonly property string micSummary: micMuted
        ? "  Muted"
        : ("  " + Math.round(micVolume * 100) + "%")

    function setSpeakerVolume(v) {
        const s = Pipewire.defaultAudioSink
        if (!s || !s.audio)
            return
        if (v > 0 && s.audio.muted)
            s.audio.muted = false
        s.audio.volume = Math.max(0, Math.min(1.0, v))
    }

    function adjustSpeakerVolume(delta) {
        setSpeakerVolume(speakerVolume + delta)
    }

    function toggleSpeakerMute() {
        const s = Pipewire.defaultAudioSink
        if (s && s.audio)
            s.audio.muted = !s.audio.muted
    }

    function setMicVolume(v) {
        const s = Pipewire.defaultAudioSource
        if (!s || !s.audio)
            return
        if (v > 0 && s.audio.muted)
            s.audio.muted = false
        s.audio.volume = Math.max(0, Math.min(1.0, v))
    }

    function adjustMicVolume(delta) {
        setMicVolume(micVolume + delta)
    }

    function toggleMicMute() {
        const s = Pipewire.defaultAudioSource
        if (s && s.audio)
            s.audio.muted = !s.audio.muted
    }

    // ---------- MPRIS helpers ----------
    readonly property var realMediaPlayers: {
        const out = []
        const list = Mpris.players.values
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (p && p.dbusName !== "org.mpris.MediaPlayer2.playerctld")
                out.push(p)
        }
        return out
    }

    readonly property var activeMediaPlayer: {
        const list = realMediaPlayers
        for (let i = 0; i < list.length; i++) {
            if (list[i].isPlaying)
                return list[i]
        }
        return list.length > 0 ? list[0] : null
    }

    onActiveMediaPlayerChanged: {
        if (activePopup === "media" && activeMediaPlayer === null)
            closePopups()
    }

    function playerGlyph(player) {
        if (!player)
            return "󰎈"
        const id = ((player.identity || "") + " " + (player.dbusName || "")).toLowerCase()
        if (id.indexOf("spotify") !== -1) return ""
        if (id.indexOf("chrom") !== -1) return ""
        if (id.indexOf("firefox") !== -1) return ""
        if (id.indexOf("mpv") !== -1) return ""
        if (id.indexOf("vlc") !== -1) return "󰕼"
        return "󰎈"
    }

    // ---------- Network helpers ----------
    readonly property bool wiredConnected: {
        const devs = Networking.devices.values
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i]
            if (d && d.type === DeviceType.Wired && d.connected && !/^(vbox|virbr|docker|br-|veth|vmnet)/.test(String(d.name || "")))
                return true
        }
        return false
    }

    readonly property var activeWifiNetwork: {
        const devs = Networking.devices.values
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i]
            if (d && d.type === DeviceType.Wifi && d.networks) {
                const nets = d.networks.values
                for (let j = 0; j < nets.length; j++) {
                    if (nets[j] && nets[j].connected)
                        return nets[j]
                }
            }
        }
        return null
    }

    readonly property bool networkConnected: wiredConnected || activeWifiNetwork !== null
    readonly property string networkLabel: {
        if (wiredConnected)
            return "Wired"
        if (activeWifiNetwork)
            return activeWifiNetwork.name || "Wi-Fi"
        return "Offline"
    }
    readonly property string networkSummary: {
        if (wiredConnected)
            return "󰈀  Wired"
        if (activeWifiNetwork)
            return wifiSignalGlyph(activeWifiNetwork.signalStrength) + "  " + (activeWifiNetwork.name || "Wi-Fi")
        return "󰖪  Offline"
    }

    function wifiSignalGlyph(sig) {
        const s = Number(sig || 0)
        const pct = s <= 1.0 ? s * 100 : s
        if (pct >= 80) return "󰤨"
        if (pct >= 60) return "󰤥"
        if (pct >= 40) return "󰤢"
        if (pct >= 20) return "󰤟"
        return "󰤯"
    }

    // ---------- Bluetooth helpers ----------
    readonly property var connectedBtDevice: {
        const list = Bluetooth.devices.values
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].connected)
                return list[i]
        }
        return null
    }

    readonly property string bluetoothLabel: {
        if (!Bluetooth.defaultAdapter || !Bluetooth.defaultAdapter.enabled)
            return "Off"
        if (connectedBtDevice)
            return connectedBtDevice.name || connectedBtDevice.deviceName || "Connected"
        return "On"
    }

    readonly property string bluetoothSummary: {
        if (!Bluetooth.defaultAdapter || !Bluetooth.defaultAdapter.enabled)
            return "  Off"
        if (connectedBtDevice) {
            const name = connectedBtDevice.name || connectedBtDevice.deviceName || "Connected"
            if (connectedBtDevice.batteryAvailable)
                return "  " + name + " " + Math.round(connectedBtDevice.battery * 100) + "%"
            return "  " + name
        }
        return "  On"
    }

    // ---------- Battery & Power Profile helpers ----------
    readonly property var batDevice: UPower.displayDevice
    readonly property bool hasBattery: !!(batDevice && batDevice.isPresent)
    readonly property int batteryPct: hasBattery ? Math.round((batDevice.percentage || 0) * 100) : 0
    readonly property bool batteryDischarging: !!(hasBattery && batDevice.state === UPowerDeviceState.Discharging)
    readonly property bool batteryWarning: batteryDischarging && batteryPct <= 30 && batteryPct > 15
    readonly property bool batteryCritical: batteryDischarging && batteryPct <= 15

    readonly property string batterySummary: {
        if (!hasBattery)
            return ""
        let icon = "󰁹"
        if (batDevice.state === UPowerDeviceState.Charging) {
            icon = "󰂄"
        } else if (batDevice.state === UPowerDeviceState.FullyCharged || batDevice.state === UPowerDeviceState.PendingCharge) {
            icon = "󰚥"
        } else {
            const icons = ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
            const idx = Math.max(0, Math.min(9, Math.floor(batteryPct / 10)))
            icon = icons[idx]
        }
        return icon + "  " + batteryPct + "%"
    }

    readonly property string batteryDetailText: {
        if (!hasBattery)
            return ""
        const parts = []
        if (batDevice.state === UPowerDeviceState.Charging) parts.push("Charging")
        else if (batDevice.state === UPowerDeviceState.FullyCharged) parts.push("Full")
        else if (batDevice.state === UPowerDeviceState.PendingCharge) parts.push("Threshold")
        else if (batDevice.state === UPowerDeviceState.Discharging) parts.push("Discharging")

        const w = Math.abs(batDevice.changeRate || 0)
        if (w >= 0.2)
            parts.push(w.toFixed(1) + " W")

        const secs = batDevice.state === UPowerDeviceState.Charging ? (batDevice.timeToFull || 0) : (batDevice.timeToEmpty || 0)
        if (secs > 60 && secs < 360000) {
            const h = Math.floor(secs / 3600)
            const m = Math.floor((secs % 3600) / 60)
            parts.push(h > 0 ? (h + "h " + m + "m") : (m + "m"))
        }
        return parts.join(" · ")
    }

    function cyclePowerProfile() {
        const cur = PowerProfiles.profile
        let next = PowerProfile.Balanced
        if (cur === PowerProfile.PowerSaver)
            next = PowerProfile.Balanced
        else if (cur === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile)
            next = PowerProfile.Performance
        else
            next = PowerProfile.PowerSaver
        PowerProfiles.profile = next
    }

    // ---------- App icon resolution (Workspaces) ----------
    function resolveAppIcon(appId) {
        if (!appId)
            return Quickshell.iconPath("application-x-executable", true)
        const raw = String(appId).trim()
        if (!raw)
            return Quickshell.iconPath("application-x-executable", true)

        const de = DesktopEntries.heuristicLookup(raw) || DesktopEntries.byId(raw)
        if (de && de.icon) {
            const p = Quickshell.iconPath(de.icon, true)
            if (p && p.length > 0)
                return p
        }

        const direct = Quickshell.iconPath(raw, true)
        if (direct && direct.length > 0)
            return direct

        const lower = raw.toLowerCase()
        const lowerPath = Quickshell.iconPath(lower, true)
        if (lowerPath && lowerPath.length > 0)
            return lowerPath

        const lastDot = lower.split(".").pop()
        if (lastDot && lastDot !== lower) {
            const dotPath = Quickshell.iconPath(lastDot, true)
            if (dotPath && dotPath.length > 0)
                return dotPath
        }

        const firstWord = lower.split(/[\s_-]+/)[0]
        if (firstWord && firstWord !== lower) {
            const wordPath = Quickshell.iconPath(firstWord, true)
            if (wordPath && wordPath.length > 0)
                return wordPath
        }

        return Quickshell.iconPath("application-x-executable", true)
    }

    // ---------- Popups & History helpers ----------
    function focusWorkspace(ws) {
        if (!ws)
            return
        if (Hyprland.usingLua)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + ws.id + " })")
        else
            ws.activate()
    }

    function focusWindowOnWorkspace(ws, toplevel) {
        if (ws && ws.id > 0)
            focusWorkspace(ws)
        if (!toplevel || !toplevel.address)
            return
        const raw = String(toplevel.address)
        const addr = raw.startsWith("0x") ? raw : ("0x" + raw)
        if (Hyprland.usingLua)
            Hyprland.dispatch('hl.dsp.focus({ window = "address:' + addr + '" })')
        else
            Hyprland.dispatch("focuswindow address:" + addr)
    }

    function stepWorkspace(delta) {
        const dir = delta > 0 ? "e+1" : "e-1"
        if (Hyprland.usingLua)
            Hyprland.dispatch('hl.dsp.focus({ workspace = "' + dir + '" })')
        else
            Hyprland.dispatch("workspace " + dir)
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

    function togglePopup(name, screenObj) {
        if (activePopup === name && (!screenObj || activePopupScreen === screenObj)) {
            closePopups()
            return
        }
        activeTrayMenu = null
        ccSection = ""
        activePopupScreen = screenObj || focusedScreen()
        activePopup = name
        if (name === "control-center")
            unreadNotifications = 0
    }

    function openControlCenter(section, screenObj) {
        if (activePopup === "control-center" && ccSection === section && (!screenObj || activePopupScreen === screenObj)) {
            closePopups()
            return
        }
        activeTrayMenu = null
        ccSection = section || ""
        activePopupScreen = screenObj || focusedScreen()
        activePopup = "control-center"
        unreadNotifications = 0
    }

    function openTrayMenu(item, screenObj, rightMargin) {
        if (!item || !item.hasMenu || !item.menu)
            return
        if (activePopup === "tray-menu" && activeTrayMenu === item.menu) {
            closePopups()
            return
        }
        ccSection = ""
        activeTrayMenu = item.menu
        trayMenuRightMargin = rightMargin !== undefined ? rightMargin : 16
        activePopupScreen = screenObj || focusedScreen()
        activePopup = "tray-menu"
    }

    onActiveTrayMenuChanged: {
        if (activePopup === "tray-menu" && activeTrayMenu === null)
            closePopups()
    }

    function findWindowForTrayItem(item) {
        if (!item)
            return null
        const rawId = String(item.id || "").toLowerCase()
            .replace(/^chrome_status_icon_\d+$/, "")
            .replace(/_status_icon_\d+$/, "")
            .trim()
        const rawTitle = String(item.title || "").toLowerCase().trim()
        const needles = [rawId, rawTitle].filter(s => s.length >= 3)
        if (needles.length === 0)
            return null

        const tops = Hyprland.toplevels.values
        for (let i = 0; i < tops.length; i++) {
            const top = tops[i]
            if (!top)
                continue
            const ipc = top.lastIpcObject || ({})
            const classes = [
                (top.wayland && top.wayland.appId ? top.wayland.appId : "").toLowerCase(),
                (ipc["class"] || "").toLowerCase(),
                (ipc.initialClass || "").toLowerCase()
            ].filter(s => s.length > 0)

            for (let j = 0; j < needles.length; j++) {
                const n = needles[j]
                for (let k = 0; k < classes.length; k++) {
                    const cls = classes[k]
                    if (cls === n || cls.endsWith("." + n) || cls.indexOf(n) !== -1)
                        return top
                }
            }
        }
        return null
    }

    function findTrayItemForApp(entry) {
        if (!entry)
            return null
        const idNorm = String(entry.id || "").toLowerCase().replace(/\.desktop$/, "").trim()
        const nameNorm = String(entry.name || "").toLowerCase().trim()
        const needles = [idNorm, nameNorm].filter(s => s.length >= 3)
        if (needles.length === 0)
            return null

        const items = SystemTray.items.values
        for (let i = 0; i < items.length; i++) {
            const item = items[i]
            if (!item || item.onlyMenu)
                continue
            const itemId = String(item.id || "").toLowerCase()
                .replace(/^chrome_status_icon_\d+$/, "")
                .replace(/_status_icon_\d+$/, "")
                .trim()
            const itemTitle = String(item.title || "").toLowerCase().trim()
            for (let j = 0; j < needles.length; j++) {
                const n = needles[j]
                if ((itemId.length > 0 && (itemId === n || itemId.endsWith("." + n)))
                    || (itemTitle.length > 0 && itemTitle === n))
                    return item
            }
        }
        return null
    }

    function activateTrayItem(item, screenObj, rightMargin) {
        if (!item)
            return
        if (item.onlyMenu) {
            openTrayMenu(item, screenObj, rightMargin)
            return
        }
        // If the app already has an open window, switch to it directly instead of
        // asking Electron to toggle-destroy/recreate its surface.
        const existing = findWindowForTrayItem(item)
        if (existing) {
            closePopups()
            focusWindowOnWorkspace(existing.workspace, existing)
            return
        }
        closePopups()
        item.activate()
    }

    function closePopups() {
        activePopup = ""
        activePopupScreen = null
        ccSection = ""
        activeTrayMenu = null
    }

    function pushHistory(entry) {
        const next = [entry].concat(notificationHistory)
        if (next.length > 25)
            next.length = 25
        notificationHistory = next
        if (activePopup !== "control-center")
            unreadNotifications += 1
    }

    function removeHistoryAt(idx) {
        if (idx < 0 || idx >= notificationHistory.length)
            return
        const next = notificationHistory.slice()
        next.splice(idx, 1)
        notificationHistory = next
    }

    function clearHistory() {
        notificationHistory = []
        unreadNotifications = 0
    }

    function launcherCacheKey(entry) {
        if (!entry)
            return ""
        if (entry.id && String(entry.id).length > 0) {
            // Quickshell's DesktopEntry.id always strips the trailing ".desktop" extension.
            return String(entry.id) + ".desktop"
        }
        return String(entry.name || "")
    }

    function saveLauncherCounts(counts) {
        const keys = Object.keys(counts)
        const lines = []
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i]
            const c = Math.floor(Number(counts[k] || 0))
            if (k.length > 0 && c > 0)
                lines.push(k + "|" + c)
        }
        launcherCacheFile.setText(lines.join("\n") + (lines.length > 0 ? "\n" : ""))
    }

    function recordLauncherUsage(appKey) {
        if (!appKey)
            return
        const next = Object.assign({}, launcherCounts)
        next[appKey] = Math.floor(Number(next[appKey] || 0)) + 1
        launcherCounts = next
        saveLauncherCounts(next)
    }

    function removeLauncherUsage(appKey) {
        if (!appKey || !(appKey in launcherCounts))
            return
        const next = Object.assign({}, launcherCounts)
        delete next[appKey]
        launcherCounts = next
        saveLauncherCounts(next)
    }

    function applyWallpaper(path) {
        if (!path)
            return
        shell.closePopups()
        Quickshell.execDetached(["set-wallpaper", path])
    }

    function toggleNightLight() {
        nightLightEnabled = !nightLightEnabled
        if (nightLightEnabled)
            Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(nightLightTemp)])
        else
            // hyprsunset keeps the last temperature value in identity mode, so set 6500K
            // before switching to identity so syncNightLight() sees Night Light as off.
            Quickshell.execDetached(["sh", "-c", "hyprctl hyprsunset temperature 6500 >/dev/null 2>&1; hyprctl hyprsunset identity >/dev/null 2>&1"])
    }

    function setNightLightTemp(kelvin) {
        const clamped = Math.max(2500, Math.min(5900, Math.round(kelvin / 100) * 100))
        if (nightLightEnabled && clamped === nightLightTemp)
            return
        nightLightTemp = clamped
        nightLightEnabled = true
        Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(clamped)])
    }

    function syncNightLight() {
        if (!nightLightSyncProc.running)
            nightLightSyncProc.running = true
    }

    function toggleCaffeine() {
        caffeineEnabled = !caffeineEnabled
    }

    function checkRecording() {
        if (!recSocket.connected) {
            recSocket.gotReply = false
            recSocket.connected = true
        }
    }

    function toggleRecording(mode) {
        closePopups()
        const m = (mode === "screen" || mode === "fullscreen") ? "fullscreen" : "region"
        Quickshell.execDetached(["hyprctl", "eval", "hl.plugin.hyprcapture.record_toggle('" + m + "')"])
        recQuickCheckTimer.restart()
    }

    Process {
        id: caffeineProc
        running: shell.caffeineEnabled
        command: [
            "systemd-inhibit",
            "--what=idle",
            "--who=Quickshell",
            "--why=Caffeine enabled",
            "--mode=block",
            "sleep",
            "infinity"
        ]
    }

    // Native Unix domain socket client for HyprCapture's recording.sock (zero subprocess forks).
    Socket {
        id: recSocket
        property bool gotReply: false
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hyprcapture/recording.sock"
        connected: false

        parser: SplitParser {
            onRead: line => {
                recSocket.gotReply = true
                recSocket.connected = false
                try {
                    const st = JSON.parse(line)
                    shell.isRecording = !!st.active
                    shell.recordingPhase = String(st.phase || "inactive")
                    shell.recordingElapsed = Math.max(0, Math.floor(Number(st.elapsed || 0)))
                } catch (e) {}
            }
        }

        onError: {
            recSocket.connected = false
            if (!recSocket.gotReply) {
                shell.isRecording = false
                shell.recordingPhase = "inactive"
                shell.recordingElapsed = 0
            }
        }
    }

    Timer {
        id: recQuickCheckTimer
        interval: 350
        repeat: false
        onTriggered: shell.checkRecording()
    }

    Timer {
        id: recPollTimer
        interval: (shell.isRecording || shell.recordingPhase === "finalizing") ? 1000 : 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: shell.checkRecording()
    }

    Process {
        id: nightLightSyncProc
        running: true
        command: ["hyprctl", "hyprsunset", "temperature"]
        stdout: SplitParser {
            onRead: data => {
                const t = parseInt(data.trim(), 10)
                if (isNaN(t))
                    return
                if (t >= 2500 && t < 6000) {
                    shell.nightLightEnabled = true
                    shell.nightLightTemp = t
                } else if (t >= 6000) {
                    shell.nightLightEnabled = false
                }
            }
        }
    }

    Component.onCompleted: {
        Hyprland.refreshToplevels()
        // Touch async D-Bus / XDG services so they initialize immediately
        const _u = UPower.displayDevice
        const _p = PowerProfiles.profile
        const _b = Bluetooth.defaultAdapter
        const _n = Networking.devices
        const _t = SystemTray.items
        const _d = DesktopEntries.applications.values
        if (_u || _p || _b || _n || _t || _d) {}
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            Hyprland.refreshToplevels()
        }
    }

    // ---------- IPC handlers ----------
    IpcHandler {
        target: "shell"

        function togglePicker(): void {
            if (shell.activePopup === "wallpaper") {
                shell.closePopups()
                return
            }
            themeFile.reload()
            listFile.reload()
            shell.togglePopup("wallpaper", shell.focusedScreen())
        }

        function toggleLauncher(): void {
            shell.togglePopup("launcher", shell.focusedScreen())
        }

        function toggleClipboard(): void {
            shell.togglePopup("clipboard", shell.focusedScreen())
        }

        function toggleWindows(): void {
            shell.togglePopup("windows", shell.focusedScreen())
        }

        function toggleEmoji(): void {
            shell.togglePopup("emoji", shell.focusedScreen())
        }

        function toggleShortcuts(): void {
            shell.togglePopup("shortcuts", shell.focusedScreen())
        }

        function togglePowerMenu(): void {
            shell.togglePopup("power", shell.focusedScreen())
        }

        function reloadTheme(): void {
            themeFile.reload()
            modeFile.reload()
        }

        function toggleControlCenter(): void {
            shell.togglePopup("control-center", shell.focusedScreen())
        }
    }

    // ---------- Theme & Wallpaper files ----------
    FileView {
        id: themeFile

        path: Quickshell.env("HOME") + "/.cache/matugen/quickshell.json"
        watchChanges: true
        printErrors: false

        function loadPalette() {
            try {
                const parsed = JSON.parse(themeFile.text())
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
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
        printErrors: false

        function loadMode() {
            try {
                const parsed = JSON.parse(modeFile.text())
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    if (typeof parsed.top_bright === "boolean")
                        shell.topBright = parsed.top_bright
                    if (typeof parsed.bar_mode === "string")
                        shell.barMode = parsed.bar_mode
                    else
                        shell.barMode = shell.topBright ? "light" : "dark_transparent"
                }
            } catch (e) {}
        }

        onLoaded: loadMode()
        onFileChanged: reload()
    }

    FileView {
        id: listFile

        path: Quickshell.env("HOME") + "/.cache/matugen/wallpapers.json"
        printErrors: false

        onLoaded: {
            try {
                const parsed = JSON.parse(listFile.text())
                if (Array.isArray(parsed))
                    shell.wallpapers = parsed
            } catch (e) {}
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                shell.wallpapers = []
        }
    }

    FileView {
        id: launcherCacheFile

        path: shell.launcherCachePath
        watchChanges: true
        printErrors: false

        function loadCounts() {
            const raw = launcherCacheFile.text() || ""
            const lines = raw.split(/\r?\n/)
            const next = {}
            for (let i = 0; i < lines.length; i++) {
                const line = lines[i]
                const sep = line.lastIndexOf("|")
                if (sep <= 0)
                    continue
                const key = line.slice(0, sep)
                const count = parseInt(line.slice(sep + 1), 10)
                if (key.length > 0 && !isNaN(count) && count > 0)
                    next[key] = count
            }
            shell.launcherCounts = next
        }

        onLoaded: loadCounts()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                shell.launcherCounts = ({})
        }
        onFileChanged: reload()
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: shell.now = new Date()
    }

    // ---------- Transparent click-outside backdrop across all monitors when any popup/modal/drawer is open ----------
    Variants {
        model: shell.activePopup !== "" ? Quickshell.screens : []

        PanelWindow {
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
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell-backdrop"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: shell.closePopups()
            }
        }
    }

    // ---------- Modular shell components ----------
    DesktopClock { shell: shell }
    Bar { shell: shell }
    Notifications { shell: shell }
    CalendarPopup { shell: shell }
    MediaPopup { shell: shell }
    TrayMenuPopup { shell: shell }
    ControlCenter { shell: shell }
    AppLauncher { shell: shell }
    ClipboardPopup { shell: shell }
    WindowSwitcherPopup { shell: shell }
    EmojiPopup { shell: shell }
    ShortcutsPopup { shell: shell }
    PowerMenu { shell: shell }
    WallpaperPicker { shell: shell }
}
