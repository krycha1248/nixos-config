import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

ShellRoot {
    id: root

    property date now: new Date()
    property var palette: ({})

    // Dynamic Material You colors
    readonly property color colPrimary: palette.primary || "#a3d398"
    readonly property color colPrimaryOutline: Qt.rgba(colPrimary.r, colPrimary.g, colPrimary.b, 0.53)
    readonly property color colSecondary: palette.secondary || "#baccb3"
    readonly property color colSurfaceBase: palette.surface || "#10140f"
    readonly property color colSurfaceInner: Qt.rgba(colSurfaceBase.r, colSurfaceBase.g, colSurfaceBase.b, 0.55)
    readonly property color colOnSurface: palette.on_surface_dark || palette.on_surface || "#e0e4da"
    readonly property color colOnSurfaceVariant: palette.on_surface_variant_dark || palette.on_surface_variant || "#c2c8bc"
    readonly property color colError: palette.error || "#ffb4ab"

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string currentUser: Quickshell.env("USER")
    readonly property string lockWallpaperUrl: "file://" + homeDir + "/.cache/matugen/lock-wallpaper.jpg"

    // Shared lock state across all monitors
    property string passwordText: ""
    property string pendingPassword: ""
    property bool isChecking: false
    property bool isUnlocking: false
    property bool isFailed: false
    property string statusError: ""
    property int shakeCounter: 0

    // Fingerprint & DPMS state (prevents Broadcom thermal lockout + blanks display after 10s idle)
    property bool fprintSupported: true
    readonly property bool fprintActive: fprintProc.running
    property bool fprintSleeping: false
    property bool fprintMatched: false
    property bool fprintRetryable: false
    property bool isSuspending: false
    property bool dpmsOff: false
    property real lastWakeAttemptMs: 0

    function startFprint() {
        if (!fprintSupported || isUnlocking || isSuspending || fprintProc.running)
            return
        fprintMatched = false
        fprintRetryable = false
        fprintSleeping = false
        fprintProc.running = true
    }

    function stopFprint() {
        fprintRetryTimer.stop()
        sleepResumeTimer.stop()
        if (fprintProc.running)
            fprintProc.running = false
    }

    function wakeFprint() {
        if (!fprintSupported || isUnlocking || isSuspending || fprintProc.running)
            return
        if (!fprintSleeping)
            return
        const t = Date.now()
        if (t - lastWakeAttemptMs < 1000)
            return
        lastWakeAttemptMs = t
        startFprint()
    }

    function turnDpmsOff() {
        if (isUnlocking || isSuspending || dpmsOff)
            return
        dpmsOff = true
        if (!dpmsOffProc.running)
            dpmsOffProc.running = true
    }

    function turnDpmsOn() {
        dpmsOff = false
        if (!dpmsOnProc.running)
            dpmsOnProc.running = true
    }

    function onUserActivity() {
        wakeFprint()
        if (isUnlocking || isSuspending)
            return
        if (dpmsOff)
            turnDpmsOn()
        dpmsTimer.restart()
    }

    function submitPassword() {
        if (passwordText.length === 0 || isChecking || isUnlocking)
            return
        isFailed = false
        statusError = ""
        isChecking = true
        pendingPassword = passwordText
        if (!pam.start()) {
            isChecking = false
            pendingPassword = ""
            triggerFailure("Authentication error")
        }
    }

    function triggerFailure(msg) {
        isFailed = true
        statusError = msg
        passwordText = ""
        shakeCounter += 1
        if (!isUnlocking && !isSuspending) {
            if (dpmsOff)
                turnDpmsOn()
            dpmsTimer.restart()
        }
    }

    function unlockSuccess() {
        if (isUnlocking)
            return
        isUnlocking = true
        isChecking = false
        isFailed = false
        statusError = ""
        passwordText = ""
        pendingPassword = ""
        dpmsTimer.stop()
        turnDpmsOn()
        stopFprint()
        if (sleepMonitor.running)
            sleepMonitor.running = false
        if (pam.active)
            pam.abort()
        unlockFinishTimer.start()
    }

    // Load dynamic Matugen palette
    FileView {
        id: themeFile
        path: root.homeDir + "/.cache/matugen/quickshell.json"
        onLoaded: {
            try {
                const parsed = JSON.parse(themeFile.text())
                if (parsed)
                    root.palette = parsed
            } catch (e) {}
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // Wait for 220ms fade-out animation, then release Wayland session lock and quit
    Timer {
        id: unlockFinishTimer
        interval: 230
        repeat: false
        onTriggered: {
            sessionLock.locked = false
            quitTimer.start()
        }
    }

    Timer {
        id: quitTimer
        interval: 50
        repeat: false
        onTriggered: Qt.quit()
    }

    Timer {
        id: fprintRetryTimer
        interval: 450
        repeat: false
        onTriggered: root.startFprint()
    }

    Timer {
        id: sleepResumeTimer
        interval: 700
        repeat: false
        onTriggered: {
            root.isSuspending = false
            root.startFprint()
            dpmsTimer.restart()
        }
    }

    // Blank displays 10s after entering lockscreen (or after last input while locked)
    Timer {
        id: dpmsTimer
        interval: 10000
        repeat: false
        onTriggered: root.turnDpmsOff()
    }

    Process {
        id: dpmsOffProc
        command: [
            "/run/current-system/sw/bin/hyprctl",
            "dispatch",
            "hl.dsp.dpms({ action = \"off\" })"
        ]
    }

    Process {
        id: dpmsOnProc
        command: [
            "/run/current-system/sw/bin/hyprctl",
            "dispatch",
            "hl.dsp.dpms({ action = \"on\" })"
        ]
    }

    // Native PAM password verification (uses /etc/pam.d/quickshell-lock, pure pam_unix)
    PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "quickshell-lock"
        user: root.currentUser

        onPamMessage: {
            if (pam.responseRequired) {
                const pw = root.pendingPassword
                root.pendingPassword = ""
                pam.respond(pw)
            }
        }

        onCompleted: (result) => {
            root.isChecking = false
            root.pendingPassword = ""
            if (result === PamResult.Success) {
                root.unlockSuccess()
            } else {
                root.triggerFailure("Wrong password")
            }
        }

        onError: (err) => {
            root.isChecking = false
            root.pendingPassword = ""
            if (!root.isUnlocking)
                root.triggerFailure("Authentication error")
        }
    }

    // Smart fprintd-verify runner: stops cleanly on thermal timeout and re-arms on user activity/wake
    Process {
        id: fprintProc
        command: [
            "/bin/sh",
            "-c",
            "command -v fprintd-verify >/dev/null 2>&1 && exec fprintd-verify \"$1\" || exit 127",
            "sh",
            root.currentUser
        ]

        stdout: SplitParser {
            onRead: (line) => {
                const lower = line.toLowerCase()
                if (lower.indexOf("verify-match") !== -1) {
                    root.fprintMatched = true
                } else if (
                    lower.indexOf("verify-no-match") !== -1 ||
                    lower.indexOf("verify-retry-scan") !== -1 ||
                    lower.indexOf("verify-finger-not-centered") !== -1 ||
                    lower.indexOf("verify-swipe-too-short") !== -1 ||
                    lower.indexOf("verify-remove-and-retry") !== -1
                ) {
                    root.fprintRetryable = true
                } else if (
                    lower.indexOf("overheating") !== -1 ||
                    lower.indexOf("verify-unknown-error") !== -1 ||
                    lower.indexOf("verify-disconnected") !== -1
                ) {
                    root.fprintSleeping = true
                }
            }
        }

        stderr: SplitParser {
            onRead: (line) => {
                const lower = line.toLowerCase()
                if (
                    lower.indexOf("no devices") !== -1 ||
                    lower.indexOf("list_devices") !== -1 ||
                    lower.indexOf("no such file") !== -1 ||
                    lower.indexOf("not enrolled") !== -1
                ) {
                    root.fprintSupported = false
                } else if (lower.indexOf("overheating") !== -1) {
                    root.fprintSleeping = true
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (root.isUnlocking || root.isSuspending)
                return

            if (exitCode === 127) {
                root.fprintSupported = false
                return
            }

            if (exitCode === 0 && root.fprintMatched) {
                root.unlockSuccess()
                return
            }

            if (!root.fprintSupported)
                return

            if (root.fprintSleeping) {
                // Broadcom sensor hit thermal cutoff; stay idle until user wakes lockscreen
                return
            }

            if (root.fprintRetryable) {
                root.triggerFailure("Fingerprint not recognized")
                fprintRetryTimer.restart()
                return
            }

            // Any other unexpected exit (e.g. USB reset, DBus timeout): pause and re-arm on activity
            root.fprintSleeping = true
        }
    }

    // Pause fprintd cleanly before suspend and automatically re-arm after resume
    Process {
        id: sleepMonitor
        running: true
        command: [
            "/run/current-system/sw/bin/dbus-monitor",
            "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"
        ]

        stdout: SplitParser {
            onRead: (line) => {
                if (line.indexOf("boolean true") !== -1) {
                    root.isSuspending = true
                    dpmsTimer.stop()
                    root.dpmsOff = true
                    root.stopFprint()
                } else if (line.indexOf("boolean false") !== -1) {
                    root.dpmsOff = false
                    root.fprintSleeping = true
                    sleepResumeTimer.restart()
                }
            }
        }
    }

    Component.onCompleted: {
        startFprint()
        dpmsTimer.restart()
    }

    // Wayland ext-session-lock-v1 across all connected monitors
    WlSessionLock {
        id: sessionLock
        locked: true

        WlSessionLockSurface {
            id: surface
            color: "#000000"

            Item {
                id: surfaceRoot
                anchors.fill: parent
                opacity: root.isUnlocking ? 0.0 : 1.0
                scale: root.isUnlocking ? 1.03 : 1.0
                transformOrigin: Item.Center

                Behavior on opacity {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }

                // Entrance fade-in
                Item {
                    id: enterWrap
                    anchors.fill: parent
                    opacity: 0.0
                    scale: 0.985
                    transformOrigin: Item.Center

                    ParallelAnimation {
                        id: enterAnim
                        NumberAnimation { target: enterWrap; property: "opacity"; to: 1.0; duration: 280; easing.type: Easing.OutCubic }
                        NumberAnimation { target: enterWrap; property: "scale";   to: 1.0; duration: 320; easing.type: Easing.OutCubic }
                    }

                    // Pre-blurred wallpaper
                    Rectangle {
                        anchors.fill: parent
                        color: root.colSurfaceBase
                    }

                    Image {
                        anchors.fill: parent
                        source: root.lockWallpaperUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: false
                        cache: true
                        mipmap: true
                    }

                    // Wake display & fingerprint sensor on any pointer movement or click + focus password field
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: root.onUserActivity()
                        onClicked: {
                            root.onUserActivity()
                            passwordInput.forceActiveFocus()
                        }
                    }

                    // =========================
                    // TIME
                    // =========================
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -180
                        text: Qt.formatTime(root.now, "HH:mm:ss")
                        color: root.colOnSurface
                        font.family: "CodeNewRoman Nerd Font Mono"
                        font.pixelSize: 96
                        renderType: Text.NativeRendering
                    }

                    // =========================
                    // DATE
                    // =========================
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -80
                        text: Qt.formatDate(root.now, "dddd, d MMMM")
                        color: root.colOnSurfaceVariant
                        font.family: "Inter"
                        font.pixelSize: 24
                        renderType: Text.NativeRendering
                    }

                    // =========================
                    // PASSWORD PILL
                    // =========================
                    Rectangle {
                        id: passwordBox
                        property real shakeOffset: 0

                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: shakeOffset
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 100
                        width: 300
                        height: 54
                        radius: 27
                        color: root.colSurfaceInner
                        scale: root.isChecking ? 0.985 : 1.0
                        border.width: 2
                        border.color: root.isFailed
                            ? root.colError
                            : (root.isChecking
                                ? root.colSecondary
                                : (root.passwordText.length > 0 ? root.colPrimary : root.colPrimaryOutline))

                        Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: passwordBox; property: "shakeOffset"; to: -12; duration: 48; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:  12; duration: 56; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:  -8; duration: 52; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:   8; duration: 52; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:  -4; duration: 46; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:   0; duration: 46; easing.type: Easing.OutQuad }
                        }

                        Connections {
                            target: root
                            function onShakeCounterChanged() {
                                shakeAnim.restart()
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Password"
                            color: root.colOnSurfaceVariant
                            opacity: root.passwordText.length === 0 ? 0.72 : 0.0
                            font.family: "Inter"
                            font.pixelSize: 16
                            renderType: Text.NativeRendering

                            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }

                        TextInput {
                            id: passwordInput
                            anchors.fill: parent
                            anchors.leftMargin: 22
                            anchors.rightMargin: 22
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "●"
                            color: root.colOnSurface
                            selectionColor: root.colPrimaryOutline
                            selectedTextColor: root.colOnSurface
                            font.family: "Inter"
                            font.pixelSize: 16
                            cursorVisible: false
                            focus: true
                            enabled: !root.isChecking && !root.isUnlocking
                            clip: true

                            Connections {
                                target: root
                                function onPasswordTextChanged() {
                                    if (passwordInput.text !== root.passwordText)
                                        passwordInput.text = root.passwordText
                                }
                            }

                            onTextEdited: {
                                root.onUserActivity()
                                root.passwordText = text
                                if (root.isFailed) {
                                    root.isFailed = false
                                    root.statusError = ""
                                }
                            }

                            Keys.onPressed: (event) => {
                                root.onUserActivity()
                                event.accepted = false
                            }
                            Keys.onReturnPressed: root.submitPassword()
                            Keys.onEnterPressed: root.submitPassword()
                            Keys.onEscapePressed: {
                                root.passwordText = ""
                                root.isFailed = false
                                root.statusError = ""
                            }
                        }
                    }

                    // Fingerprint status / error hint below password pill
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: passwordBox.bottom
                        anchors.topMargin: 14
                        spacing: 7
                        opacity: (root.isFailed && root.statusError !== "") ? 0.95 : (root.fprintActive ? 0.65 : 0.0)

                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                        Text {
                            visible: !(root.isFailed && root.statusError !== "") && root.fprintActive
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰈷"
                            color: root.colOnSurfaceVariant
                            font.family: "CodeNewRoman Nerd Font Mono"
                            font.pixelSize: 15
                            renderType: Text.NativeRendering
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isFailed && root.statusError !== ""
                                ? root.statusError
                                : (root.fprintActive ? "Touch sensor to unlock" : "")
                            color: root.isFailed ? root.colError : root.colOnSurfaceVariant
                            font.family: "Inter"
                            font.pixelSize: 13
                            renderType: Text.NativeRendering

                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                    }

                    Component.onCompleted: {
                        enterAnim.start()
                        passwordInput.forceActiveFocus()
                    }
                }
            }
        }
    }
}
