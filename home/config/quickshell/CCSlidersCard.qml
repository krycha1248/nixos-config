import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    required property var shell
    required property var controller

    Layout.fillWidth: true
    implicitHeight: slidersCol.implicitHeight + 28
    radius: shell.radiusCard
    color: shell.colGlassSubtle
    border.width: 1
    border.color: shell.colOutline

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
                color: spkMuteArea.containsMouse ? root.shell.colContainerHigh : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: root.shell.speakerIcon
                    color: root.shell.speakerMuted ? root.shell.colMuted : root.shell.colPrimary
                    font.family: root.shell.fontMono
                    font.pixelSize: 19
                }
                MouseArea {
                    id: spkMuteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shell.toggleSpeakerMute()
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
                    color: root.shell.colContainerHigh

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * (root.shell.speakerMuted ? 0 : Math.min(1, root.shell.speakerVolume))
                        radius: 5
                        color: root.shell.colPrimary
                    }
                }

                WheelHandler {
                    onWheel: event => {
                        if (event.angleDelta.y > 0)
                            root.shell.adjustSpeakerVolume(0.05)
                        else if (event.angleDelta.y < 0)
                            root.shell.adjustSpeakerVolume(-0.05)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function updateFromX(mx) {
                        if (width <= 0) return
                        const v = Math.max(0, Math.min(1, mx / width))
                        root.shell.setSpeakerVolume(v)
                    }
                    onPressed: mouse => updateFromX(mouse.x)
                    onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                }
            }

            Text {
                Layout.preferredWidth: 46
                horizontalAlignment: Text.AlignRight
                text: root.shell.speakerMuted ? "Mute" : (Math.round(root.shell.speakerVolume * 100) + "%")
                color: root.shell.colMuted
                font.family: root.shell.fontMono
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
                color: micMuteArea.containsMouse ? root.shell.colContainerHigh : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: root.shell.micMuted ? "" : ""
                    color: root.shell.micMuted ? root.shell.colMuted : root.shell.colSecondary
                    font.family: root.shell.fontMono
                    font.pixelSize: 19
                }
                MouseArea {
                    id: micMuteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shell.toggleMicMute()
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
                    color: root.shell.colContainerHigh

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * (root.shell.micMuted ? 0 : Math.min(1, root.shell.micVolume))
                        radius: 5
                        color: root.shell.colSecondary
                    }
                }

                WheelHandler {
                    onWheel: event => {
                        if (event.angleDelta.y > 0)
                            root.shell.adjustMicVolume(0.05)
                        else if (event.angleDelta.y < 0)
                            root.shell.adjustMicVolume(-0.05)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function updateFromX(mx) {
                        if (width <= 0) return
                        const v = Math.max(0, Math.min(1, mx / width))
                        root.shell.setMicVolume(v)
                    }
                    onPressed: mouse => updateFromX(mouse.x)
                    onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                }
            }

            Text {
                Layout.preferredWidth: 46
                horizontalAlignment: Text.AlignRight
                text: root.shell.micMuted ? "Mute" : (Math.round(root.shell.micVolume * 100) + "%")
                color: root.shell.colMuted
                font.family: root.shell.fontMono
                font.pixelSize: 14
            }
        }

        // Brightness slider
        RowLayout {
            visible: root.shell.hasBacklight
            Layout.fillWidth: true
            spacing: 12

            Item {
                width: 34
                height: 34
                Text {
                    anchors.centerIn: parent
                    text: "󰃠"
                    color: root.shell.colTertiary
                    font.family: root.shell.fontMono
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
                    color: root.shell.colContainerHigh

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * (root.shell.brightnessPct / 100.0)
                        radius: 5
                        color: root.shell.colTertiary
                    }
                }

                WheelHandler {
                    onWheel: event => {
                        if (event.angleDelta.y > 0)
                            root.controller.setBrightness(root.shell.brightnessPct + 5)
                        else if (event.angleDelta.y < 0)
                            root.controller.setBrightness(root.shell.brightnessPct - 5)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function updateFromX(mx) {
                        if (width <= 0) return
                        const pct = Math.max(5, Math.round(Math.max(0, Math.min(1, mx / width)) * 100))
                        root.controller.setBrightness(pct)
                    }
                    onPressed: mouse => {
                        root.controller.brightnessDragging = true
                        updateFromX(mouse.x)
                    }
                    onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                    onReleased: {
                        root.controller.brightnessDragging = false
                        root.controller.flushPendingBrightness()
                    }
                    onCanceled: {
                        root.controller.brightnessDragging = false
                        root.controller.flushPendingBrightness()
                    }
                }
            }

            Text {
                Layout.preferredWidth: 46
                horizontalAlignment: Text.AlignRight
                text: root.shell.brightnessPct + "%"
                color: root.shell.colMuted
                font.family: root.shell.fontMono
                font.pixelSize: 14
            }
        }

        // Night Light temperature slider (visible when Night Light is active)
        RowLayout {
            visible: root.shell.nightLightEnabled
            Layout.fillWidth: true
            spacing: 12

            Item {
                width: 34
                height: 34
                Text {
                    anchors.centerIn: parent
                    text: "󰖔"
                    color: root.shell.colTertiary
                    font.family: root.shell.fontMono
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
                    color: root.shell.colContainerHigh

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * Math.max(0, Math.min(1, (root.shell.nightLightTemp - 2500) / 3400.0))
                        radius: 5
                        color: root.shell.colTertiary
                    }
                }

                WheelHandler {
                    onWheel: event => {
                        if (event.angleDelta.y > 0)
                            root.shell.setNightLightTemp(root.shell.nightLightTemp + 100)
                        else if (event.angleDelta.y < 0)
                            root.shell.setNightLightTemp(root.shell.nightLightTemp - 100)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function updateFromX(mx) {
                        if (width <= 0) return
                        const ratio = Math.max(0, Math.min(1, mx / width))
                        root.shell.setNightLightTemp(2500 + ratio * 3400)
                    }
                    onPressed: mouse => updateFromX(mouse.x)
                    onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
                }
            }

            Text {
                Layout.preferredWidth: 46
                horizontalAlignment: Text.AlignRight
                text: root.shell.nightLightTemp + "K"
                color: root.shell.colMuted
                font.family: root.shell.fontMono
                font.pixelSize: 13
            }
        }
    }
}
