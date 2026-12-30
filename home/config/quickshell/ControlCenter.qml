import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland

LazyLoader {
    id: ccLoader
    required property var shell

    active: shell.activePopup === "control-center"

    PanelWindow {
        id: ccWin

        property double lastBrightnessSetMs: 0
        property bool brightnessDragging: false
        property bool hasInternalBacklight: false
        property int cpuPct: 0
        property int ramPct: 0
        property string ramLabel: ""
        property int cpuTempC: 0
        property double prevCpuTot: -1
        property double prevCpuIdle: -1
        property var audioCardProfiles: []

        readonly property var wifiDevice: {
            const devs = Networking.devices.values
            for (let i = 0; i < devs.length; i++) {
                if (devs[i] && devs[i].type === DeviceType.Wifi)
                    return devs[i]
            }
            return null
        }

        readonly property var sortedWifiNetworks: {
            if (!wifiDevice || !wifiDevice.networks)
                return []
            const seen = ({})
            const out = []
            const list = wifiDevice.networks.values
            for (let i = 0; i < list.length; i++) {
                const n = list[i]
                if (!n || !n.name)
                    continue
                if (seen[n.name])
                    continue
                seen[n.name] = true
                out.push(n)
            }
            out.sort((a, b) => {
                if (a.connected !== b.connected) return a.connected ? -1 : 1
                if (a.known !== b.known) return a.known ? -1 : 1
                return (b.signalStrength || 0) - (a.signalStrength || 0)
            })
            return out.slice(0, 8)
        }

        readonly property var pairedBtDevices: {
            const out = []
            const list = Bluetooth.devices.values
            for (let i = 0; i < list.length; i++) {
                const d = list[i]
                if (d && (d.paired || d.connected))
                    out.push(d)
            }
            out.sort((a, b) => (a.connected === b.connected ? 0 : (a.connected ? -1 : 1)))
            return out
        }

        function isSmartFilterNode(n) {
            if (!n) return false
            const props = n.properties || ({})
            if (props["filter.smart"] === "true" || props["filter.smart"] === true)
                return true
            const name = n.name || ""
            return name.indexOf("filter.") === 0
                || name === "echo_cancel_source"
                || name === "rnnoise_source"
        }

        readonly property var audioSinks: {
            const out = []
            const list = Pipewire.nodes.values
            for (let i = 0; i < list.length; i++) {
                const n = list[i]
                if (n && n.audio && n.isSink && !n.isStream && !isSmartFilterNode(n))
                    out.push(n)
            }
            return out
        }

        readonly property var audioSources: {
            const out = []
            const list = Pipewire.nodes.values
            for (let i = 0; i < list.length; i++) {
                const n = list[i]
                if (n && n.audio && !n.isSink && !n.isStream && !isSmartFilterNode(n))
                    out.push(n)
            }
            return out
        }

        Process {
            id: cardProfilesProc
            running: ccLoader.shell.ccSection === "audio"
            command: [
                "sh", "-c",
                "pw-dump | jq -c '[.[] | select(.type == \"PipeWire:Interface:Device\" and (.info.props.\"media.class\" == \"Audio/Device\") and ((.info.props.\"device.name\" // \"\") | startswith(\"alsa_card.\"))) | .id as $id | (.info.params.Profile[0].index // -1) as $active | (.info.params.EnumProfile // []) as $all | ($all | map(select(.available == \"yes\") | .name)) as $availNames | $all[] | select(.available == \"yes\" and (.name | startswith(\"output:\"))) | .name as $n | select(($n | contains(\"+input:\")) or (($availNames | index($n + \"+input:analog-stereo\")) == null)) | {cardId: $id, index, name: $n, description, active: (.index == $active)}]'"
            ]
            stdout: SplitParser {
                onRead: data => {
                    try {
                        const parsed = JSON.parse(data)
                        if (Array.isArray(parsed))
                            ccWin.audioCardProfiles = parsed
                    } catch (e) {}
                }
            }
        }

        Timer {
            id: cardProfilesRefreshTimer
            interval: 250
            repeat: false
            onTriggered: {
                if (!cardProfilesProc.running)
                    cardProfilesProc.running = true
            }
        }

        Connections {
            target: ccLoader.shell
            function onCcSectionChanged() {
                if (ccLoader.shell.ccSection === "audio" && !cardProfilesProc.running)
                    cardProfilesProc.running = true
            }
        }

        function setAudioCardProfile(cardId, profileIndex) {
            Quickshell.execDetached(["wpctl", "set-profile", String(cardId), String(profileIndex)])
            cardProfilesRefreshTimer.restart()
        }

        Process {
            id: brightReadProc
            command: [
                "sh", "-c",
                "val=$(brightnessctl -c backlight -m 2>/dev/null | cut -d, -f4 | tr -d '%'); " +
                "if [ -n \"$val\" ]; then echo \"BL $val\"; exit 0; fi; " +
                "has_ddc=0; for conn in /sys/class/drm/card*-*; do [ -d \"$conn\" ] || continue; " +
                "name=$(basename \"$conn\"); name=\"${name#card*-}\"; " +
                "case \"$name\" in eDP-*|LVDS-*) continue ;; esac; " +
                "[ \"$(cat \"$conn/status\" 2>/dev/null)\" = connected ] || continue; " +
                "bus=''; if [ -e \"$conn/ddc\" ]; then t=$(basename \"$(readlink -f \"$conn/ddc\")\"); [ \"${t#i2c-}\" != \"$t\" ] && bus=\"${t#i2c-}\"; fi; " +
                "if [ -z \"$bus\" ]; then for t in \"$conn\"/i2c-*; do [ -e \"$t\" ] || continue; t=$(basename \"$t\"); [ \"${t#i2c-}\" != \"$t\" ] && bus=\"${t#i2c-}\" && break; done; fi; " +
                "if [ -n \"$bus\" ] && [ -r \"/dev/i2c-$bus\" ] && [ -w \"/dev/i2c-$bus\" ]; then has_ddc=1; break; fi; done; " +
                "if [ \"$has_ddc\" -eq 1 ]; then pct=$(cat \"${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness/desktop.pct\" 2>/dev/null || echo 50); echo \"DDC $pct\"; else echo NONE; fi"
            ]
            stdout: SplitParser {
                onRead: data => {
                    if (ccWin.brightnessDragging || (Date.now() - ccWin.lastBrightnessSetMs) < 700)
                        return
                    const parts = data.trim().split(/\s+/)
                    if (parts[0] === "BL" || parts[0] === "DDC") {
                        const v = parseInt(parts[1], 10)
                        if (!isNaN(v)) {
                            ccLoader.shell.brightnessPct = Math.max(5, Math.min(100, v))
                            ccLoader.shell.hasBacklight = true
                            ccWin.hasInternalBacklight = (parts[0] === "BL")
                        }
                    } else if (parts[0] === "NONE") {
                        ccLoader.shell.hasBacklight = false
                        ccWin.hasInternalBacklight = false
                    }
                }
            }
        }

        Timer {
            id: brightPollTimer
            interval: 500
            running: ccWin.hasInternalBacklight
            repeat: true
            onTriggered: {
                if (!ccWin.brightnessDragging
                        && (Date.now() - ccWin.lastBrightnessSetMs) >= 700
                        && !brightReadProc.running)
                    brightReadProc.running = true
            }
        }

        property double lastBrightnessExecMs: 0
        property int pendingBrightnessPct: -1
        property int lastAppliedBrightnessPct: -1

        function flushPendingBrightness() {
            if (ccWin.pendingBrightnessPct >= 5) {
                brightApplyTimer.stop()
                const pct = ccWin.pendingBrightnessPct
                ccWin.pendingBrightnessPct = -1
                ccWin.applyBrightnessNow(pct)
            }
        }

        Timer {
            id: brightApplyTimer
            interval: 35
            repeat: false
            onTriggered: ccWin.flushPendingBrightness()
        }

        function applyBrightnessNow(clamped) {
            ccWin.lastBrightnessExecMs = Date.now()
            ccWin.lastAppliedBrightnessPct = clamped
            Quickshell.execDetached(["osd-control", "brightness-set", String(clamped)])
        }

        function setBrightness(pct) {
            const clamped = Math.max(5, Math.min(100, Math.round(pct)))
            ccWin.lastBrightnessSetMs = Date.now()
            if (clamped === ccLoader.shell.brightnessPct && clamped === ccWin.lastAppliedBrightnessPct && ccWin.pendingBrightnessPct < 0)
                return
            ccLoader.shell.brightnessPct = clamped
            ccLoader.shell.hasBacklight = true

            const now = Date.now()
            if ((now - ccWin.lastBrightnessExecMs) >= 35 && !brightApplyTimer.running) {
                ccWin.pendingBrightnessPct = -1
                ccWin.applyBrightnessNow(clamped)
            } else {
                ccWin.pendingBrightnessPct = clamped
                if (!brightApplyTimer.running)
                    brightApplyTimer.start()
            }
        }

        Process {
            id: sysStatsProc
            command: [
                "sh",
                "-c",
                "awk 'NR==1{idle=$5+$6; tot=$2+$3+$4+$5+$6+$7+$8; printf \"CPU %.0f %.0f\\n\", tot, idle}' /proc/stat; " +
                "awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{printf \"MEM %d %d\\n\", t-a, t}' /proc/meminfo; " +
                "t=0; for z in /sys/class/thermal/thermal_zone*; do [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue; ty=$(cat \"$z/type\" 2>/dev/null); v=$(cat \"$z/temp\" 2>/dev/null); case \"$ty\" in x86_pkg_temp|TCPU*|coretemp*) t=$v; break;; esac; [ \"$v\" -gt \"$t\" ] 2>/dev/null && t=$v; done; echo \"TEMP $t\""
            ]
            stdout: SplitParser {
                onRead: line => {
                    const parts = line.trim().split(/\s+/)
                    if (parts[0] === "CPU" && parts.length >= 3) {
                        const tot = Number(parts[1])
                        const idle = Number(parts[2])
                        if (ccWin.prevCpuTot >= 0 && tot > ccWin.prevCpuTot) {
                            const dTot = tot - ccWin.prevCpuTot
                            const dIdle = Math.max(0, idle - ccWin.prevCpuIdle)
                            ccWin.cpuPct = Math.max(0, Math.min(100, Math.round(((dTot - dIdle) / dTot) * 100)))
                        }
                        ccWin.prevCpuTot = tot
                        ccWin.prevCpuIdle = idle
                    } else if (parts[0] === "MEM" && parts.length >= 3) {
                        const usedKb = Number(parts[1])
                        const totKb = Number(parts[2])
                        if (totKb > 0) {
                            ccWin.ramPct = Math.max(0, Math.min(100, Math.round((usedKb / totKb) * 100)))
                            const usedGb = (usedKb / 1048576).toFixed(1)
                            const totGb = Math.round(totKb / 1048576)
                            ccWin.ramLabel = usedGb + "/" + totGb + "G"
                        }
                    } else if (parts[0] === "TEMP" && parts.length >= 2) {
                        const mc = Number(parts[1])
                        if (!isNaN(mc) && mc > 0)
                            ccWin.cpuTempC = Math.round(mc / 1000)
                    }
                }
            }
        }

        Timer {
            id: sysStatsFirstTimer
            interval: 250
            running: true
            repeat: false
            onTriggered: {
                if (!sysStatsProc.running)
                    sysStatsProc.running = true
            }
        }

        Timer {
            id: sysStatsTimer
            interval: 2000
            running: true
            repeat: true
            onTriggered: {
                if (!sysStatsProc.running)
                    sysStatsProc.running = true
            }
        }

        Connections {
            target: Networking
            function onWifiEnabledChanged() {
                if (ccWin.wifiDevice)
                    ccWin.wifiDevice.scannerEnabled = Networking.wifiEnabled
            }
        }

        Component.onCompleted: {
            brightReadProc.running = true
            sysStatsProc.running = true
            ccLoader.shell.syncNightLight()
            ccLoader.shell.unreadNotifications = 0
            if (wifiDevice && Networking.wifiEnabled)
                wifiDevice.scannerEnabled = true
        }

        Component.onDestruction: {
            ccWin.flushPendingBrightness()
            if (wifiDevice)
                wifiDevice.scannerEnabled = false
        }

        screen: ccLoader.shell.activePopupScreen || ccLoader.shell.focusedScreen()

        anchors {
            top: true
            bottom: true
            right: true
        }

        margins {
            top: 10
            right: 12
            bottom: 12
        }

        implicitWidth: 462
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-drawer"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: ccLoader.shell.radiusModal
            color: ccLoader.shell.colGlass

            HyprBorder {
                shell: ccLoader.shell
                radius: ccLoader.shell.radiusModal
            }

            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onEscapePressed: ccLoader.shell.closePopups()

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 14

                // ---------- Header: Date & quick session actions ----------
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: Qt.formatTime(ccLoader.shell.now, "HH:mm")
                            color: ccLoader.shell.colText
                            font.family: ccLoader.shell.fontMono
                            font.pixelSize: 26
                            font.bold: true
                        }

                        Text {
                            text: Qt.formatDate(ccLoader.shell.now, "dddd, d MMMM")
                            color: ccLoader.shell.colMuted
                            font.family: ccLoader.shell.fontSans
                            font.pixelSize: 14
                        }
                    }

                    // Wallpaper picker shortcut
                    Rectangle {
                        width: 40
                        height: 40
                        radius: 10
                        color: wallBtnArea.containsMouse ? ccLoader.shell.colPrimary : ccLoader.shell.colGlassSubtle
                        Text {
                            anchors.centerIn: parent
                            text: "󰸉"
                            color: wallBtnArea.containsMouse ? ccLoader.shell.colOnPrimary : ccLoader.shell.colText
                            font.family: ccLoader.shell.fontMono
                            font.pixelSize: 19
                        }
                        MouseArea {
                            id: wallBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ccLoader.shell.closePopups()
                                Quickshell.execDetached(["set-wallpaper"])
                            }
                        }
                    }

                    // Lock screen
                    Rectangle {
                        width: 40
                        height: 40
                        radius: 10
                        color: lockBtnArea.containsMouse ? ccLoader.shell.colPrimary : ccLoader.shell.colGlassSubtle
                        Text {
                            anchors.centerIn: parent
                            text: "󰌾"
                            color: lockBtnArea.containsMouse ? ccLoader.shell.colOnPrimary : ccLoader.shell.colText
                            font.family: ccLoader.shell.fontMono
                            font.pixelSize: 19
                        }
                        MouseArea {
                            id: lockBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ccLoader.shell.closePopups()
                                Quickshell.execDetached(["qs-lock"])
                            }
                        }
                    }

                    // Power menu
                    Rectangle {
                        width: 40
                        height: 40
                        radius: 10
                        color: pwrBtnArea.containsMouse ? ccLoader.shell.colError : ccLoader.shell.colGlassSubtle
                        Text {
                            anchors.centerIn: parent
                            text: "󰐥"
                            color: pwrBtnArea.containsMouse ? ccLoader.shell.colOnPrimary : ccLoader.shell.colError
                            font.family: ccLoader.shell.fontMono
                            font.pixelSize: 19
                        }
                        MouseArea {
                            id: pwrBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ccLoader.shell.togglePopup("power", ccLoader.shell.activePopupScreen || ccLoader.shell.focusedScreen())
                            }
                        }
                    }
                }

                // ---------- Scrollable body ----------
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: ccBody.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: ccBody
                        width: parent.width
                        spacing: 12

                        // 1. Quick toggle tiles (Wi-Fi, Bluetooth, DND)
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: 10
                            columnSpacing: 10

                            // Wi-Fi tile
                            Rectangle {
                                id: wifiTile
                                Layout.fillWidth: true
                                Layout.preferredHeight: 64
                                radius: ccLoader.shell.radiusCard
                                readonly property bool isOn: Networking.wifiEnabled || ccLoader.shell.wiredConnected
                                color: isOn
                                    ? Qt.rgba(ccLoader.shell.colPrimary.r, ccLoader.shell.colPrimary.g, ccLoader.shell.colPrimary.b, 0.24)
                                    : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: isOn ? ccLoader.shell.colPrimary : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        RowLayout {
                                            anchors.fill: parent
                                            spacing: 12

                                            Text {
                                                text: ccLoader.shell.wiredConnected ? "󰈀" : (Networking.wifiEnabled ? "󰤨" : "󰤭")
                                                color: wifiTile.isOn ? ccLoader.shell.colPrimary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 21
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: ccLoader.shell.wiredConnected ? "Ethernet" : "Wi-Fi"
                                                    color: ccLoader.shell.colText
                                                    font.family: ccLoader.shell.fontSans
                                                    font.pixelSize: 15
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: ccLoader.shell.networkLabel
                                                    color: ccLoader.shell.colMuted
                                                    font.family: ccLoader.shell.fontSans
                                                    font.pixelSize: 13
                                                    elide: Text.ElideRight
                                                    textFormat: Text.PlainText
                                                }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                                        }
                                    }

                                    Rectangle {
                                        width: 30
                                        height: 30
                                        radius: 8
                                        color: netExpArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: ccLoader.shell.ccSection === "network" ? "󰅃" : "󰅀"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 18
                                        }
                                        MouseArea {
                                            id: netExpArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ccLoader.shell.ccSection = (ccLoader.shell.ccSection === "network" ? "" : "network")
                                        }
                                    }
                                }
                            }

                            // Bluetooth tile
                            Rectangle {
                                id: btTile
                                Layout.fillWidth: true
                                Layout.preferredHeight: 64
                                radius: ccLoader.shell.radiusCard
                                readonly property bool isOn: !!(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled)
                                color: isOn
                                    ? Qt.rgba(ccLoader.shell.colSecondary.r, ccLoader.shell.colSecondary.g, ccLoader.shell.colSecondary.b, 0.24)
                                    : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: isOn ? ccLoader.shell.colSecondary : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        RowLayout {
                                            anchors.fill: parent
                                            spacing: 12

                                            Text {
                                                text: ""
                                                color: btTile.isOn ? ccLoader.shell.colSecondary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 21
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "Bluetooth"
                                                    color: ccLoader.shell.colText
                                                    font.family: ccLoader.shell.fontSans
                                                    font.pixelSize: 15
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: ccLoader.shell.bluetoothLabel
                                                    color: ccLoader.shell.colMuted
                                                    font.family: ccLoader.shell.fontSans
                                                    font.pixelSize: 13
                                                    elide: Text.ElideRight
                                                    textFormat: Text.PlainText
                                                }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (Bluetooth.defaultAdapter)
                                                    Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: 30
                                        height: 30
                                        radius: 8
                                        color: btExpArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: ccLoader.shell.ccSection === "bluetooth" ? "󰅃" : "󰅀"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 18
                                        }
                                        MouseArea {
                                            id: btExpArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ccLoader.shell.ccSection = (ccLoader.shell.ccSection === "bluetooth" ? "" : "bluetooth")
                                        }
                                    }
                                }
                            }

                            // Do Not Disturb tile
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                color: ccLoader.shell.dndEnabled
                                    ? Qt.rgba(ccLoader.shell.colTertiary.r, ccLoader.shell.colTertiary.g, ccLoader.shell.colTertiary.b, 0.24)
                                    : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: ccLoader.shell.dndEnabled ? ccLoader.shell.colTertiary : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: ccLoader.shell.dndEnabled ? "󰂛" : "󰂚"
                                        color: ccLoader.shell.dndEnabled ? ccLoader.shell.colTertiary : ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "Do Not Disturb"
                                            color: ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            text: ccLoader.shell.dndEnabled ? "Silenced" : "Active"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccLoader.shell.dndEnabled = !ccLoader.shell.dndEnabled
                                }
                            }

                            // Audio devices expander tile
                            Rectangle {
                                id: audioTile
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                readonly property bool open: ccLoader.shell.ccSection === "audio"
                                color: open
                                    ? Qt.rgba(ccLoader.shell.colPrimary.r, ccLoader.shell.colPrimary.g, ccLoader.shell.colPrimary.b, 0.24)
                                    : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: open ? ccLoader.shell.colPrimary : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: "󰓃"
                                        color: audioTile.open ? ccLoader.shell.colPrimary : ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "Audio Devices"
                                            color: ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: Pipewire.defaultAudioSink ? (Pipewire.defaultAudioSink.description || Pipewire.defaultAudioSink.nickname || "Default") : "Default"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccLoader.shell.ccSection = (ccLoader.shell.ccSection === "audio" ? "" : "audio")
                                }
                            }

                            // Night Light tile (hyprsunset)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                color: ccLoader.shell.nightLightEnabled
                                    ? Qt.rgba(ccLoader.shell.colTertiary.r, ccLoader.shell.colTertiary.g, ccLoader.shell.colTertiary.b, 0.24)
                                    : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: ccLoader.shell.nightLightEnabled ? ccLoader.shell.colTertiary : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: ccLoader.shell.nightLightEnabled ? "󰖔" : "󰖨"
                                        color: ccLoader.shell.nightLightEnabled ? ccLoader.shell.colTertiary : ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "Night Light"
                                            color: ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            text: ccLoader.shell.nightLightEnabled ? (ccLoader.shell.nightLightTemp + "K") : "Off"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccLoader.shell.toggleNightLight()
                                }
                            }

                            // Clipboard history tile
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                color: clipTileArea.containsMouse ? ccLoader.shell.colContainerHigh : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: "󰅌"
                                        color: ccLoader.shell.colPrimary
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "Clipboard"
                                            color: ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            text: "History"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    id: clipTileArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccLoader.shell.togglePopup("clipboard", ccLoader.shell.activePopupScreen || ccLoader.shell.focusedScreen())
                                }
                            }

                            // Caffeine (Keep Awake) tile
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                color: ccLoader.shell.caffeineEnabled
                                    ? Qt.rgba(ccLoader.shell.colSecondary.r, ccLoader.shell.colSecondary.g, ccLoader.shell.colSecondary.b, 0.24)
                                    : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: ccLoader.shell.caffeineEnabled ? ccLoader.shell.colSecondary : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: ccLoader.shell.caffeineEnabled ? "󰅶" : "󰾪"
                                        color: ccLoader.shell.caffeineEnabled ? ccLoader.shell.colSecondary : ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "Caffeine"
                                            color: ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            text: ccLoader.shell.caffeineEnabled ? "Keeping awake" : "Off"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccLoader.shell.toggleCaffeine()
                                }
                            }

                            // Screen Record tile
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                color: ccLoader.shell.isRecording
                                    ? Qt.rgba(ccLoader.shell.colError.r, ccLoader.shell.colError.g, ccLoader.shell.colError.b, 0.24)
                                    : recTileArea.containsMouse ? ccLoader.shell.colContainerHigh : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: ccLoader.shell.isRecording ? ccLoader.shell.colError : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: "󰑊"
                                        color: ccLoader.shell.isRecording ? ccLoader.shell.colError : ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "Record"
                                            color: ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            text: ccLoader.shell.isRecording ? "Click to stop" : "Select region"
                                            color: ccLoader.shell.isRecording ? ccLoader.shell.colError : ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    id: recTileArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccLoader.shell.toggleRecording("region")
                                }
                            }
                        }

                        // ---------- Expandable inline Wi-Fi list ----------
                        Rectangle {
                            visible: ccLoader.shell.ccSection === "network"
                            Layout.fillWidth: true
                            implicitHeight: wifiCol.implicitHeight + 20
                            radius: ccLoader.shell.radiusCard
                            color: ccLoader.shell.colGlassSubtle
                            border.width: 1
                            border.color: ccLoader.shell.colOutline

                            ColumnLayout {
                                id: wifiCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: "Wi-Fi Networks"
                                        color: ccLoader.shell.colText
                                        font.family: ccLoader.shell.fontSans
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    Rectangle {
                                        height: 24
                                        implicitWidth: nmtuiTxt.implicitWidth + 12
                                        radius: 6
                                        color: nmtuiArea.containsMouse ? ccLoader.shell.colPrimary : ccLoader.shell.colGlassSubtle
                                        Text {
                                            id: nmtuiTxt
                                            anchors.centerIn: parent
                                            text: "nmtui"
                                            color: nmtuiArea.containsMouse ? ccLoader.shell.colOnPrimary : ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            id: nmtuiArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                ccLoader.shell.closePopups()
                                                Quickshell.execDetached(["uwsm", "app", "--", "kitty", "nmtui"])
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: !Networking.wifiEnabled
                                    text: "Wi-Fi is turned off"
                                    color: ccLoader.shell.colMuted
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 12
                                }

                                Text {
                                    visible: Networking.wifiEnabled && ccWin.sortedWifiNetworks.length === 0
                                    text: "Scanning for networks..."
                                    color: ccLoader.shell.colMuted
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: Networking.wifiEnabled ? ccWin.sortedWifiNetworks : []
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        height: 34
                                        radius: 8
                                        color: modelData.connected
                                            ? Qt.rgba(ccLoader.shell.colPrimary.r, ccLoader.shell.colPrimary.g, ccLoader.shell.colPrimary.b, 0.22)
                                            : wItemArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: ccLoader.shell.wifiSignalGlyph(modelData.signalStrength)
                                                color: modelData.connected ? ccLoader.shell.colPrimary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name
                                                color: ccLoader.shell.colText
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 12
                                                font.bold: modelData.connected
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                            Text {
                                                text: modelData.connected ? "Connected" : (modelData.known ? "Saved" : "")
                                                color: modelData.connected ? ccLoader.shell.colPrimary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 11
                                            }
                                        }

                                        MouseArea {
                                            id: wItemArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (modelData.connected) {
                                                    modelData.disconnect()
                                                } else if (modelData.known) {
                                                    modelData.connect()
                                                } else {
                                                    ccLoader.shell.closePopups()
                                                    Quickshell.execDetached(["uwsm", "app", "--", "kitty", "nmtui"])
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ---------- Expandable inline Bluetooth devices ----------
                        Rectangle {
                            visible: ccLoader.shell.ccSection === "bluetooth"
                            Layout.fillWidth: true
                            implicitHeight: btCol.implicitHeight + 20
                            radius: ccLoader.shell.radiusCard
                            color: ccLoader.shell.colGlassSubtle
                            border.width: 1
                            border.color: ccLoader.shell.colOutline

                            ColumnLayout {
                                id: btCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: "Bluetooth Devices"
                                        color: ccLoader.shell.colText
                                        font.family: ccLoader.shell.fontSans
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    Rectangle {
                                        height: 24
                                        implicitWidth: btuiTxt.implicitWidth + 12
                                        radius: 6
                                        color: btuiArea.containsMouse ? ccLoader.shell.colSecondary : ccLoader.shell.colGlassSubtle
                                        Text {
                                            id: btuiTxt
                                            anchors.centerIn: parent
                                            text: "bluetuith"
                                            color: btuiArea.containsMouse ? ccLoader.shell.colOnPrimary : ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            id: btuiArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                ccLoader.shell.closePopups()
                                                Quickshell.execDetached(["uwsm", "app", "--", "kitty", "bluetuith"])
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: ccWin.pairedBtDevices.length === 0
                                    text: "No paired Bluetooth devices"
                                    color: ccLoader.shell.colMuted
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: ccWin.pairedBtDevices
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        height: 34
                                        radius: 8
                                        color: modelData.connected
                                            ? Qt.rgba(ccLoader.shell.colSecondary.r, ccLoader.shell.colSecondary.g, ccLoader.shell.colSecondary.b, 0.22)
                                            : btDevArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: ""
                                                color: modelData.connected ? ccLoader.shell.colSecondary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name || modelData.deviceName || modelData.address
                                                color: ccLoader.shell.colText
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 12
                                                font.bold: modelData.connected
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                            Text {
                                                text: {
                                                    if (modelData.connected) {
                                                        return modelData.batteryAvailable
                                                            ? (Math.round(modelData.battery * 100) + "%")
                                                            : "Connected"
                                                    }
                                                    return "Connect"
                                                }
                                                color: modelData.connected ? ccLoader.shell.colSecondary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 11
                                            }
                                        }

                                        MouseArea {
                                            id: btDevArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (modelData.connected)
                                                    modelData.disconnect()
                                                else
                                                    modelData.connect()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ---------- Expandable Audio Output / Input switcher ----------
                        Rectangle {
                            visible: ccLoader.shell.ccSection === "audio"
                            Layout.fillWidth: true
                            implicitHeight: audioDevCol.implicitHeight + 20
                            radius: ccLoader.shell.radiusCard
                            color: ccLoader.shell.colGlassSubtle
                            border.width: 1
                            border.color: ccLoader.shell.colOutline

                            ColumnLayout {
                                id: audioDevCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 6

                                Text {
                                    text: "Output Devices"
                                    color: ccLoader.shell.colPrimary
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Repeater {
                                    model: ccWin.audioSinks
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isDef: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.id === modelData.id
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: 8
                                        color: isDef
                                            ? Qt.rgba(ccLoader.shell.colPrimary.r, ccLoader.shell.colPrimary.g, ccLoader.shell.colPrimary.b, 0.22)
                                            : sinkArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: isDef ? "󰄬" : "󰓃"
                                                color: isDef ? ccLoader.shell.colPrimary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.description || modelData.nickname || modelData.name
                                                color: ccLoader.shell.colText
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 12
                                                font.bold: isDef
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        MouseArea {
                                            id: sinkArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Pipewire.preferredDefaultAudioSink = modelData
                                        }
                                    }
                                }

                                Text {
                                    visible: ccWin.audioSources.length > 0
                                    Layout.topMargin: 4
                                    text: "Input Devices"
                                    color: ccLoader.shell.colSecondary
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Repeater {
                                    model: ccWin.audioSources
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isDef: Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.id === modelData.id
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: 8
                                        color: isDef
                                            ? Qt.rgba(ccLoader.shell.colSecondary.r, ccLoader.shell.colSecondary.g, ccLoader.shell.colSecondary.b, 0.22)
                                            : srcArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: isDef ? "󰄬" : ""
                                                color: isDef ? ccLoader.shell.colSecondary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.description || modelData.nickname || modelData.name
                                                color: ccLoader.shell.colText
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 12
                                                font.bold: isDef
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        MouseArea {
                                            id: srcArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Pipewire.preferredDefaultAudioSource = modelData
                                        }
                                    }
                                }

                                Text {
                                    visible: ccWin.audioCardProfiles.length > 1
                                    Layout.topMargin: 4
                                    text: "Audio Profile"
                                    color: ccLoader.shell.colPrimary
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Repeater {
                                    model: ccWin.audioCardProfiles.length > 1 ? ccWin.audioCardProfiles : []
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isAct: !!modelData.active
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: 8
                                        color: isAct
                                            ? Qt.rgba(ccLoader.shell.colPrimary.r, ccLoader.shell.colPrimary.g, ccLoader.shell.colPrimary.b, 0.22)
                                            : profArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: isAct ? "󰄬" : (modelData.name.indexOf("hdmi") !== -1 ? "󰍹" : "󰓃")
                                                color: isAct ? ccLoader.shell.colPrimary : ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.description || modelData.name
                                                color: ccLoader.shell.colText
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 12
                                                font.bold: isAct
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        MouseArea {
                                            id: profArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ccWin.setAudioCardProfile(modelData.cardId, modelData.index)
                                        }
                                    }
                                }
                            }
                        }

                        // 2. Sliders card (Volume, Microphone, Brightness)
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: slidersCol.implicitHeight + 28
                            radius: ccLoader.shell.radiusCard
                            color: ccLoader.shell.colGlassSubtle
                            border.width: 1
                            border.color: ccLoader.shell.colOutline

                            ColumnLayout {
                                id: slidersCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 12

                                // Speaker slider
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    Rectangle {
                                        width: 34
                                        height: 34
                                        radius: 9
                                        color: spkMuteArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: ccLoader.shell.speakerIcon
                                            color: ccLoader.shell.speakerMuted ? ccLoader.shell.colMuted : ccLoader.shell.colPrimary
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 19
                                        }
                                        MouseArea {
                                            id: spkMuteArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ccLoader.shell.toggleSpeakerMute()
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: 24

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 10
                                            radius: 5
                                            color: ccLoader.shell.colContainerHigh

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: parent.width * (ccLoader.shell.speakerMuted ? 0 : Math.min(1, ccLoader.shell.speakerVolume))
                                                radius: 5
                                                color: ccLoader.shell.colPrimary
                                            }
                                        }

                                        WheelHandler {
                                            onWheel: event => {
                                                if (event.angleDelta.y > 0)
                                                    ccLoader.shell.adjustSpeakerVolume(0.05)
                                                else if (event.angleDelta.y < 0)
                                                    ccLoader.shell.adjustSpeakerVolume(-0.05)
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            function updateFromX(mx) {
                                                const v = Math.max(0, Math.min(1, mx / width))
                                                ccLoader.shell.setSpeakerVolume(v)
                                            }
                                            onPressed: mouse => updateFromX(mouse.x)
                                            onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 46
                                        horizontalAlignment: Text.AlignRight
                                        text: ccLoader.shell.speakerMuted ? "Mute" : (Math.round(ccLoader.shell.speakerVolume * 100) + "%")
                                        color: ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 14
                                    }
                                }

                                // Microphone slider
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    Rectangle {
                                        width: 34
                                        height: 34
                                        radius: 9
                                        color: micMuteArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: ccLoader.shell.micMuted ? "" : ""
                                            color: ccLoader.shell.micMuted ? ccLoader.shell.colMuted : ccLoader.shell.colSecondary
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 19
                                        }
                                        MouseArea {
                                            id: micMuteArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ccLoader.shell.toggleMicMute()
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: 24

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 10
                                            radius: 5
                                            color: ccLoader.shell.colContainerHigh

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: parent.width * (ccLoader.shell.micMuted ? 0 : Math.min(1, ccLoader.shell.micVolume))
                                                radius: 5
                                                color: ccLoader.shell.colSecondary
                                            }
                                        }

                                        WheelHandler {
                                            onWheel: event => {
                                                if (event.angleDelta.y > 0)
                                                    ccLoader.shell.adjustMicVolume(0.05)
                                                else if (event.angleDelta.y < 0)
                                                    ccLoader.shell.adjustMicVolume(-0.05)
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            function updateFromX(mx) {
                                                const v = Math.max(0, Math.min(1, mx / width))
                                                ccLoader.shell.setMicVolume(v)
                                            }
                                            onPressed: mouse => updateFromX(mouse.x)
                                            onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 46
                                        horizontalAlignment: Text.AlignRight
                                        text: ccLoader.shell.micMuted ? "Mute" : (Math.round(ccLoader.shell.micVolume * 100) + "%")
                                        color: ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 14
                                    }
                                }

                                // Brightness slider
                                RowLayout {
                                    visible: ccLoader.shell.hasBacklight
                                    Layout.fillWidth: true
                                    spacing: 12

                                    Item {
                                        width: 34
                                        height: 34
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰃠"
                                            color: ccLoader.shell.colTertiary
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 19
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: 24

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 10
                                            radius: 5
                                            color: ccLoader.shell.colContainerHigh

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: parent.width * (ccLoader.shell.brightnessPct / 100.0)
                                                radius: 5
                                                color: ccLoader.shell.colTertiary
                                            }
                                        }

                                        WheelHandler {
                                            onWheel: event => {
                                                if (event.angleDelta.y > 0)
                                                    ccWin.setBrightness(ccLoader.shell.brightnessPct + 5)
                                                else if (event.angleDelta.y < 0)
                                                    ccWin.setBrightness(ccLoader.shell.brightnessPct - 5)
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            function updateFromX(mx) {
                                                const pct = 5 + Math.round(Math.max(0, Math.min(1, mx / width)) * 95)
                                                ccWin.setBrightness(pct)
                                            }
                                            onPressed: mouse => {
                                                ccWin.brightnessDragging = true
                                                updateFromX(mouse.x)
                                            }
                                            onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                                            onReleased: {
                                                ccWin.brightnessDragging = false
                                                ccWin.flushPendingBrightness()
                                            }
                                            onCanceled: {
                                                ccWin.brightnessDragging = false
                                                ccWin.flushPendingBrightness()
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 46
                                        horizontalAlignment: Text.AlignRight
                                        text: ccLoader.shell.brightnessPct + "%"
                                        color: ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 14
                                    }
                                }

                                // Night Light temperature slider (visible when Night Light is active)
                                RowLayout {
                                    visible: ccLoader.shell.nightLightEnabled
                                    Layout.fillWidth: true
                                    spacing: 12

                                    Item {
                                        width: 34
                                        height: 34
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰖔"
                                            color: ccLoader.shell.colTertiary
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 19
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: 24

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 10
                                            radius: 5
                                            color: ccLoader.shell.colContainerHigh

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: parent.width * Math.max(0, Math.min(1, (ccLoader.shell.nightLightTemp - 2500) / 3400.0))
                                                radius: 5
                                                color: ccLoader.shell.colTertiary
                                            }
                                        }

                                        WheelHandler {
                                            onWheel: event => {
                                                if (event.angleDelta.y > 0)
                                                    ccLoader.shell.setNightLightTemp(ccLoader.shell.nightLightTemp + 100)
                                                else if (event.angleDelta.y < 0)
                                                    ccLoader.shell.setNightLightTemp(ccLoader.shell.nightLightTemp - 100)
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            function updateFromX(mx) {
                                                const ratio = Math.max(0, Math.min(1, mx / width))
                                                ccLoader.shell.setNightLightTemp(2500 + ratio * 3400)
                                            }
                                            onPressed: mouse => updateFromX(mouse.x)
                                            onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 46
                                        horizontalAlignment: Text.AlignRight
                                        text: ccLoader.shell.nightLightTemp + "K"
                                        color: ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 13
                                    }
                                }
                            }
                        }

                        // 2b. Compact System Stats card (CPU / RAM / Temp — polled only while open)
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: statsRow.implicitHeight + 22
                            radius: ccLoader.shell.radiusCard
                            color: ccLoader.shell.colGlassSubtle
                            border.width: 1
                            border.color: ccLoader.shell.colOutline

                            RowLayout {
                                id: statsRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 14

                                // CPU
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "󰻠 CPU"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 12
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: ccWin.cpuPct + "%"
                                            color: ccWin.cpuPct >= 85 ? ccLoader.shell.colError : ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 5
                                        radius: 3
                                        color: ccLoader.shell.colContainerHigh
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: parent.width * (ccWin.cpuPct / 100.0)
                                            radius: 3
                                            color: ccWin.cpuPct >= 85 ? ccLoader.shell.colError : ccLoader.shell.colPrimary
                                        }
                                    }
                                }

                                // RAM
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "󰍛 RAM"
                                            color: ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 12
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: ccWin.ramLabel || (ccWin.ramPct + "%")
                                            color: ccWin.ramPct >= 85 ? ccLoader.shell.colError : ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 5
                                        radius: 3
                                        color: ccLoader.shell.colContainerHigh
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: parent.width * (ccWin.ramPct / 100.0)
                                            radius: 3
                                            color: ccWin.ramPct >= 85 ? ccLoader.shell.colError : ccLoader.shell.colSecondary
                                        }
                                    }
                                }

                                // Temp
                                ColumnLayout {
                                    Layout.preferredWidth: 74
                                    spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "󰔏"
                                            color: ccWin.cpuTempC >= 80 ? ccLoader.shell.colError : ccLoader.shell.colTertiary
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 12
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: ccWin.cpuTempC > 0 ? (ccWin.cpuTempC + "°C") : "—"
                                            color: ccWin.cpuTempC >= 80 ? ccLoader.shell.colError : ccLoader.shell.colText
                                            font.family: ccLoader.shell.fontMono
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 5
                                        radius: 3
                                        color: ccLoader.shell.colContainerHigh
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: parent.width * Math.max(0, Math.min(1, (ccWin.cpuTempC - 25) / 70.0))
                                            radius: 3
                                            color: ccWin.cpuTempC >= 80 ? ccLoader.shell.colError : ccLoader.shell.colTertiary
                                        }
                                    }
                                }
                            }
                        }

                        // 3. Power Profile & Battery card
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: pwrCol.implicitHeight + 28
                            radius: ccLoader.shell.radiusCard
                            color: ccLoader.shell.colGlassSubtle
                            border.width: 1
                            border.color: ccLoader.shell.colOutline

                            ColumnLayout {
                                id: pwrCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 10

                                RowLayout {
                                    visible: ccLoader.shell.hasBattery
                                    Layout.fillWidth: true
                                    Text {
                                        text: ccLoader.shell.batterySummary
                                        color: ccLoader.shell.colPrimary
                                        font.family: ccLoader.shell.fontMono
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: ccLoader.shell.batteryDetailText
                                        color: ccLoader.shell.colMuted
                                        font.family: ccLoader.shell.fontSans
                                        font.pixelSize: 13
                                    }
                                }

                                // 3-way Power Profile selector
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: [
                                            { id: PowerProfile.PowerSaver, label: "Saver", icon: "󰌪" },
                                            { id: PowerProfile.Balanced, label: "Balanced", icon: "󰾅" },
                                            { id: PowerProfile.Performance, label: "Perf", icon: "󰓅" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool isSel: PowerProfiles.profile === modelData.id
                                            Layout.fillWidth: true
                                            height: 38
                                            radius: 9
                                            color: isSel
                                                ? ccLoader.shell.colPrimary
                                                : profArea.containsMouse ? ccLoader.shell.colContainerHigh : Qt.rgba(ccLoader.shell.colContainerHigh.r, ccLoader.shell.colContainerHigh.g, ccLoader.shell.colContainerHigh.b, 0.55)

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.icon + " " + modelData.label
                                                color: isSel ? ccLoader.shell.colOnPrimary : ccLoader.shell.colText
                                                font.family: ccLoader.shell.fontMono
                                                font.pixelSize: 14
                                                font.bold: isSel
                                            }

                                            MouseArea {
                                                id: profArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: PowerProfiles.profile = modelData.id
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 4. Notification History
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: "Notifications (" + ccLoader.shell.notificationHistory.length + ")"
                                    color: ccLoader.shell.colText
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 15
                                    font.bold: true
                                }
                                Rectangle {
                                    visible: ccLoader.shell.notificationHistory.length > 0
                                    height: 28
                                    implicitWidth: clrTxt.implicitWidth + 16
                                    radius: 7
                                    color: clrArea.containsMouse ? ccLoader.shell.colError : ccLoader.shell.colGlassSubtle
                                    Text {
                                        id: clrTxt
                                        anchors.centerIn: parent
                                        text: "Clear all"
                                        color: clrArea.containsMouse ? ccLoader.shell.colOnPrimary : ccLoader.shell.colText
                                        font.family: ccLoader.shell.fontSans
                                        font.pixelSize: 13
                                    }
                                    MouseArea {
                                        id: clrArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ccLoader.shell.clearHistory()
                                    }
                                }
                            }

                            Rectangle {
                                visible: ccLoader.shell.notificationHistory.length === 0
                                Layout.fillWidth: true
                                height: 74
                                radius: ccLoader.shell.radiusCard
                                color: ccLoader.shell.colGlassSubtle

                                Text {
                                    anchors.centerIn: parent
                                    text: ccLoader.shell.dndEnabled ? "Do Not Disturb is enabled" : "No recent notifications"
                                    color: ccLoader.shell.colMuted
                                    font.family: ccLoader.shell.fontSans
                                    font.pixelSize: 14
                                }
                            }

                            Repeater {
                                model: ccLoader.shell.notificationHistory
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    implicitHeight: hRow.implicitHeight + 24
                                    radius: ccLoader.shell.radiusCard
                                    color: ccLoader.shell.colGlassSubtle
                                    border.width: 1
                                    border.color: ccLoader.shell.colOutline

                                    RowLayout {
                                        id: hRow
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 12
                                        spacing: 12

                                        Item {
                                            readonly property bool tintIcon: !!(modelData.icon && modelData.icon.indexOf("-symbolic") !== -1)
                                            visible: !!(modelData.icon && modelData.icon.length > 0 && histImg.status !== Image.Error)
                                            Layout.preferredWidth: 36
                                            Layout.preferredHeight: 36
                                            Layout.alignment: Qt.AlignTop

                                            Image {
                                                id: histImg
                                                anchors.fill: parent
                                                source: modelData.icon || ""
                                                sourceSize.width: 48
                                                sourceSize.height: 48
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                                visible: !parent.tintIcon
                                            }

                                            MultiEffect {
                                                anchors.fill: histImg
                                                source: histImg
                                                visible: parent.tintIcon && histImg.status === Image.Ready
                                                brightness: 1.0
                                                colorization: 1.0
                                                colorizationColor: ccLoader.shell.colPrimary
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.summary || "Notification"
                                                    color: ccLoader.shell.colText
                                                    font.family: ccLoader.shell.fontSans
                                                    font.pixelSize: 15
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                    textFormat: Text.PlainText
                                                }
                                                Text {
                                                    text: modelData.time || ""
                                                    color: ccLoader.shell.colMuted
                                                    font.family: ccLoader.shell.fontMono
                                                    font.pixelSize: 12
                                                }
                                            }

                                            Text {
                                                visible: !!(modelData.body && modelData.body.length > 0)
                                                Layout.fillWidth: true
                                                text: modelData.body || ""
                                                color: ccLoader.shell.colMuted
                                                font.family: ccLoader.shell.fontSans
                                                font.pixelSize: 14
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 3
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        Rectangle {
                                            Layout.alignment: Qt.AlignTop
                                            width: 26
                                            height: 26
                                            radius: 7
                                            color: rmArea.containsMouse ? ccLoader.shell.colContainerHigh : "transparent"
                                            Text {
                                                anchors.centerIn: parent
                                                text: "×"
                                                color: ccLoader.shell.colMuted
                                                font.pixelSize: 18
                                            }
                                            MouseArea {
                                                id: rmArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ccLoader.shell.removeHistoryAt(index)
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
    }
}
