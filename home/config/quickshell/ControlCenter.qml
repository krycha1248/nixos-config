import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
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
            const bestByName = ({})
            const list = wifiDevice.networks.values
            for (let i = 0; i < list.length; i++) {
                const n = list[i]
                if (!n || !n.name)
                    continue
                const prev = bestByName[n.name]
                if (!prev
                        || (n.connected && !prev.connected)
                        || (n.connected === prev.connected && n.known && !prev.known)
                        || (n.connected === prev.connected && n.known === prev.known && (n.signalStrength || 0) > (prev.signalStrength || 0))) {
                    bestByName[n.name] = n
                }
            }
            const out = Object.keys(bestByName).map(k => bestByName[k])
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
            command: [
                "sh", "-c",
                "pw-dump | jq -c '[.[] | select(.type == \"PipeWire:Interface:Device\" and (.info.props.\"media.class\" == \"Audio/Device\") and ((.info.props.\"device.name\" // \"\") | startswith(\"alsa_card.\"))) | .id as $id | (.info.props.\"device.nick\" // .info.props.\"device.description\" // \"\") as $cardName | (.info.params.Profile[0].index // -1) as $active | (.info.params.EnumProfile // []) as $all | ($all | map(select(.available == \"yes\") | .name)) as $availNames | [$all[] | select(.available == \"yes\" and (.name | startswith(\"output:\"))) | .name as $n | select(($n | contains(\"+input:\")) or (($availNames | index($n + \"+input:analog-stereo\")) == null)) | {cardId: $id, cardName: $cardName, index, name: $n, description, active: (.index == $active)}] | select(length > 1) | .[]]'"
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
            interval: 400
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
                "val=$(brightnessctl -c backlight -m 2>/dev/null | head -n 1 | cut -d, -f4 | tr -d '%'); " +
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
                "awk 'NR==1{idle=$5+$6; tot=$2+$3+$4+$5+$6+$7+$8+$9; printf \"CPU %.0f %.0f\\n\", tot, idle}' /proc/stat; " +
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
            if (ccLoader.shell.ccSection === "audio")
                cardProfilesProc.running = true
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
                                readonly property bool isOn: ccLoader.shell.wiredConnected || (ccWin.wifiDevice !== null && Networking.wifiEnabled)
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
                                                text: ccLoader.shell.wiredConnected ? "󰈀" : ((ccWin.wifiDevice !== null && Networking.wifiEnabled) ? "󰤨" : "󰤭")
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
                                            onClicked: {
                                                if (ccLoader.shell.wiredConnected || !ccWin.wifiDevice)
                                                    ccLoader.shell.ccSection = (ccLoader.shell.ccSection === "network" ? "" : "network")
                                                else
                                                    Networking.wifiEnabled = !Networking.wifiEnabled
                                            }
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
                                id: recTile
                                readonly property bool finalizing: !ccLoader.shell.isRecording && ccLoader.shell.recordingPhase === "finalizing"
                                readonly property bool activeOrSaving: ccLoader.shell.isRecording || finalizing
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                radius: ccLoader.shell.radiusCard
                                color: activeOrSaving
                                    ? Qt.rgba(ccLoader.shell.colError.r, ccLoader.shell.colError.g, ccLoader.shell.colError.b, 0.24)
                                    : recTileArea.containsMouse ? ccLoader.shell.colContainerHigh : ccLoader.shell.colGlassSubtle
                                border.width: 1
                                border.color: activeOrSaving ? ccLoader.shell.colError : ccLoader.shell.colOutline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    Text {
                                        text: "󰑊"
                                        color: recTile.activeOrSaving ? ccLoader.shell.colError : ccLoader.shell.colMuted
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
                                            text: recTile.finalizing
                                                ? "Saving..."
                                                : (ccLoader.shell.isRecording ? "Click to stop" : "Select region")
                                            color: recTile.activeOrSaving ? ccLoader.shell.colError : ccLoader.shell.colMuted
                                            font.family: ccLoader.shell.fontSans
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    id: recTileArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: recTile.finalizing ? Qt.ArrowCursor : Qt.PointingHandCursor
                                    onClicked: {
                                        if (!recTile.finalizing)
                                            ccLoader.shell.toggleRecording("region")
                                    }
                                }
                            }
                        }

                        CCNetworkSection {
                            shell: ccLoader.shell
                            networks: ccWin.sortedWifiNetworks
                            hasWifi: ccWin.wifiDevice !== null
                        }

                        CCBluetoothSection {
                            shell: ccLoader.shell
                            devices: ccWin.pairedBtDevices
                        }

                        CCAudioSection {
                            shell: ccLoader.shell
                            sinks: ccWin.audioSinks
                            sources: ccWin.audioSources
                            cardProfiles: ccWin.audioCardProfiles
                            onSelectProfile: (cardId, profileIndex) => ccWin.setAudioCardProfile(cardId, profileIndex)
                        }

                        CCSlidersCard {
                            shell: ccLoader.shell
                            controller: ccWin
                        }

                        CCStatsCard {
                            shell: ccLoader.shell
                            cpuPct: ccWin.cpuPct
                            ramPct: ccWin.ramPct
                            ramLabel: ccWin.ramLabel
                            cpuTempC: ccWin.cpuTempC
                        }

                        CCPowerCard {
                            shell: ccLoader.shell
                        }

                        CCNotificationsSection {
                            shell: ccLoader.shell
                        }
                    }
                }
            }
        }
    }
}
