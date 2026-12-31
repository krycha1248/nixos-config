import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland

LazyLoader {
    id: mediaLoader
    required property var shell

    active: shell.activePopup === "media" && shell.activeMediaPlayer !== null

    PanelWindow {
        id: mediaWin

        property string selectedDbusName: ""
        readonly property var allPlayers: mediaLoader.shell.realMediaPlayers
        readonly property var player: {
            if (allPlayers.length === 0)
                return null
            if (selectedDbusName.length > 0) {
                for (let i = 0; i < allPlayers.length; i++) {
                    if (allPlayers[i] && allPlayers[i].dbusName === selectedDbusName)
                        return allPlayers[i]
                }
            }
            return mediaLoader.shell.activeMediaPlayer || allPlayers[0]
        }

        property real displayPos: player ? (player.position || 0) : 0

        onPlayerChanged: {
            displayPos = player ? (player.position || 0) : 0
        }

        function fmtTime(sec) {
            const s = Math.max(0, Math.floor(sec || 0))
            const m = Math.floor(s / 60)
            const r = s % 60
            return m + ":" + (r < 10 ? "0" : "") + r
        }

        Timer {
            interval: 1000
            running: !!(mediaWin.player && mediaWin.player.isPlaying)
            repeat: true
            onTriggered: {
                if (mediaWin.player && !seekArea.pressed)
                    mediaWin.displayPos = mediaWin.player.position || 0
            }
        }

        Connections {
            target: mediaWin.player
            function onPositionChanged() {
                if (mediaWin.player && !seekArea.pressed)
                    mediaWin.displayPos = mediaWin.player.position || 0
            }
            function onTrackTitleChanged() {
                if (mediaWin.player)
                    mediaWin.displayPos = mediaWin.player.position || 0
            }
        }

        screen: mediaLoader.shell.activePopupScreen || mediaLoader.shell.focusedScreen()

        anchors {
            top: true
            right: true
        }

        margins {
            top: 10
            right: 16
        }

        implicitWidth: 432
        implicitHeight: mediaCol.implicitHeight + 38
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: mediaLoader.shell.radiusPanel
            color: mediaLoader.shell.colGlass

            HyprBorder {
                shell: mediaLoader.shell
                radius: mediaLoader.shell.radiusPanel
            }

            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onEscapePressed: mediaLoader.shell.closePopups()
            Keys.onSpacePressed: {
                if (mediaWin.player && mediaWin.player.canTogglePlaying)
                    mediaWin.player.togglePlaying()
            }

            ColumnLayout {
                id: mediaCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 16

                // Player switcher pills (shown if 2+ players exist)
                Flow {
                    visible: mediaWin.allPlayers.length > 1
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: mediaWin.allPlayers
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool isSel: mediaWin.player === modelData
                            height: 30
                            width: Math.min(mediaCol.width, pTabTxt.implicitWidth + 18)
                            radius: 8
                            color: isSel ? mediaLoader.shell.colPrimary : mediaLoader.shell.colGlassSubtle

                            Text {
                                id: pTabTxt
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 14)
                                text: mediaLoader.shell.playerGlyph(modelData) + " " + (modelData.identity || "Player")
                                color: isSel ? mediaLoader.shell.colOnPrimary : mediaLoader.shell.colText
                                font.family: mediaLoader.shell.fontMono
                                font.pixelSize: 13
                                font.bold: isSel
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    mediaWin.selectedDbusName = modelData.dbusName || ""
                                    if (mediaWin.player)
                                        mediaWin.displayPos = mediaWin.player.position || 0
                                }
                            }
                        }
                    }
                }

                // Cover + metadata
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 88
                        radius: 12
                        color: mediaLoader.shell.colContainerHigh
                        clip: true

                        Image {
                            id: bigCover
                            anchors.fill: parent
                            source: mediaWin.player ? (mediaWin.player.trackArtUrl || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: bigCover.status !== Image.Ready
                            text: "󰎈"
                            color: mediaLoader.shell.colPrimary
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 38
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: mediaWin.player ? (mediaWin.player.trackTitle || "Nothing playing") : ""
                            color: mediaLoader.shell.colText
                            font.family: mediaLoader.shell.fontSans
                            font.pixelSize: 17
                            font.bold: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            text: mediaWin.player ? (mediaWin.player.trackArtist || "") : ""
                            color: mediaLoader.shell.colMuted
                            font.family: mediaLoader.shell.fontSans
                            font.pixelSize: 15
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            text: mediaWin.player ? (mediaWin.player.trackAlbum || mediaWin.player.identity || "") : ""
                            color: Qt.rgba(mediaLoader.shell.colMuted.r, mediaLoader.shell.colMuted.g, mediaLoader.shell.colMuted.b, 0.78)
                            font.family: mediaLoader.shell.fontSans
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }
                }

                // Seekable progress bar
                ColumnLayout {
                    visible: !!(mediaWin.player && mediaWin.player.lengthSupported && mediaWin.player.length > 0)
                    Layout.fillWidth: true
                    spacing: 5

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 16

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 8
                            radius: 4
                            color: Qt.rgba(mediaLoader.shell.colContainerHigh.r, mediaLoader.shell.colContainerHigh.g, mediaLoader.shell.colContainerHigh.b, 0.85)

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: {
                                    const len = mediaWin.player ? (mediaWin.player.length || 1) : 1
                                    const frac = Math.max(0, Math.min(1, mediaWin.displayPos / len))
                                    return parent.width * frac
                                }
                                radius: 4
                                color: mediaLoader.shell.colPrimary
                            }
                        }

                        MouseArea {
                            id: seekArea
                            anchors.fill: parent
                            enabled: !!(mediaWin.player && mediaWin.player.canSeek && mediaWin.player.positionSupported)
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            function seekToX(mx) {
                                if (width <= 0 || !mediaWin.player || !mediaWin.player.length)
                                    return
                                const frac = Math.max(0, Math.min(1, mx / width))
                                const target = frac * mediaWin.player.length
                                mediaWin.player.position = target
                                mediaWin.displayPos = target
                            }
                            onPressed: mouse => seekToX(mouse.x)
                            onPositionChanged: mouse => { if (pressed) seekToX(mouse.x) }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: mediaWin.fmtTime(mediaWin.displayPos)
                            color: mediaLoader.shell.colMuted
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 13
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: mediaWin.fmtTime(mediaWin.player ? mediaWin.player.length : 0)
                            color: mediaLoader.shell.colMuted
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 13
                        }
                    }
                }

                // Transport buttons
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 16

                    Rectangle {
                        visible: !!(mediaWin.player && mediaWin.player.shuffleSupported)
                        width: 38
                        height: 38
                        radius: 9
                        color: (mediaWin.player && mediaWin.player.shuffle)
                            ? Qt.rgba(mediaLoader.shell.colPrimary.r, mediaLoader.shell.colPrimary.g, mediaLoader.shell.colPrimary.b, 0.25)
                            : shufArea.containsMouse ? mediaLoader.shell.colContainerHigh : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "󰒟"
                            color: (mediaWin.player && mediaWin.player.shuffle) ? mediaLoader.shell.colPrimary : mediaLoader.shell.colMuted
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 18
                        }

                        MouseArea {
                            id: shufArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (mediaWin.player) mediaWin.player.shuffle = !mediaWin.player.shuffle
                        }
                    }

                    Rectangle {
                        readonly property bool canPrev: !!(mediaWin.player && mediaWin.player.canGoPrevious)
                        width: 42
                        height: 42
                        radius: 11
                        opacity: canPrev ? 1.0 : 0.35
                        color: (canPrev && mPrevArea.containsMouse) ? mediaLoader.shell.colContainerHigh : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "󰒮"
                            color: mediaLoader.shell.colText
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 22
                        }
                        MouseArea {
                            id: mPrevArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: parent.canPrev
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (mediaWin.player && mediaWin.player.canGoPrevious) mediaWin.player.previous()
                        }
                    }

                    Rectangle {
                        width: 52
                        height: 52
                        radius: 26
                        color: mediaLoader.shell.colPrimary
                        Text {
                            anchors.centerIn: parent
                            text: (mediaWin.player && mediaWin.player.isPlaying) ? "󰏤" : "󰐊"
                            color: mediaLoader.shell.colOnPrimary
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 24
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (mediaWin.player && mediaWin.player.canTogglePlaying) mediaWin.player.togglePlaying()
                        }
                    }

                    Rectangle {
                        readonly property bool canNext: !!(mediaWin.player && mediaWin.player.canGoNext)
                        width: 42
                        height: 42
                        radius: 11
                        opacity: canNext ? 1.0 : 0.35
                        color: (canNext && mNextArea.containsMouse) ? mediaLoader.shell.colContainerHigh : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "󰒭"
                            color: mediaLoader.shell.colText
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 22
                        }
                        MouseArea {
                            id: mNextArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: parent.canNext
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (mediaWin.player && mediaWin.player.canGoNext) mediaWin.player.next()
                        }
                    }

                    Rectangle {
                        visible: !!(mediaWin.player && mediaWin.player.loopSupported)
                        width: 38
                        height: 38
                        radius: 9
                        color: (mediaWin.player && mediaWin.player.loopState !== MprisLoopState.None)
                            ? Qt.rgba(mediaLoader.shell.colPrimary.r, mediaLoader.shell.colPrimary.g, mediaLoader.shell.colPrimary.b, 0.25)
                            : loopArea.containsMouse ? mediaLoader.shell.colContainerHigh : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: (mediaWin.player && mediaWin.player.loopState === MprisLoopState.Track) ? "󰑘" : "󰑖"
                            color: (mediaWin.player && mediaWin.player.loopState !== MprisLoopState.None)
                                ? mediaLoader.shell.colPrimary
                                : mediaLoader.shell.colMuted
                            font.family: mediaLoader.shell.fontMono
                            font.pixelSize: 18
                        }

                        MouseArea {
                            id: loopArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!mediaWin.player)
                                    return
                                if (mediaWin.player.loopState === MprisLoopState.None)
                                    mediaWin.player.loopState = MprisLoopState.Playlist
                                else if (mediaWin.player.loopState === MprisLoopState.Playlist)
                                    mediaWin.player.loopState = MprisLoopState.Track
                                else
                                    mediaWin.player.loopState = MprisLoopState.None
                            }
                        }
                    }
                }
            }
        }
    }
}
