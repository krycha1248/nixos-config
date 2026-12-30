import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

Rectangle {
    id: root
    required property var shell
    required property var devices

    visible: shell.ccSection === "bluetooth"
    Layout.fillWidth: true
    implicitHeight: btCol.implicitHeight + 20
    radius: shell.radiusCard
    color: shell.colGlassSubtle
    border.width: 1
    border.color: shell.colOutline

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
                color: root.shell.colText
                font.family: root.shell.fontSans
                font.pixelSize: 12
                font.bold: true
            }
            Rectangle {
                height: 24
                implicitWidth: btuiTxt.implicitWidth + 12
                radius: 6
                color: btuiArea.containsMouse ? root.shell.colSecondary : root.shell.colGlassSubtle
                Text {
                    id: btuiTxt
                    anchors.centerIn: parent
                    text: "bluetuith"
                    color: btuiArea.containsMouse ? root.shell.colOnPrimary : root.shell.colText
                    font.family: root.shell.fontMono
                    font.pixelSize: 11
                }
                MouseArea {
                    id: btuiArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.shell.closePopups()
                        Quickshell.execDetached(["uwsm", "app", "--", "kitty", "bluetuith"])
                    }
                }
            }
        }

        Text {
            visible: !Bluetooth.defaultAdapter
            text: "No Bluetooth adapter"
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 12
        }

        Text {
            visible: !!(Bluetooth.defaultAdapter && !Bluetooth.defaultAdapter.enabled)
            text: "Bluetooth is turned off"
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 12
        }

        Text {
            visible: !!(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled && root.devices.length === 0)
            text: "No paired Bluetooth devices"
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 12
        }

        Repeater {
            model: (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled) ? root.devices : []
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true
                height: 34
                radius: 8
                color: modelData.connected
                    ? Qt.rgba(root.shell.colSecondary.r, root.shell.colSecondary.g, root.shell.colSecondary.b, 0.22)
                    : btDevArea.containsMouse ? root.shell.colContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        text: ""
                        color: modelData.connected ? root.shell.colSecondary : root.shell.colMuted
                        font.family: root.shell.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.name || modelData.deviceName || modelData.address
                        color: root.shell.colText
                        font.family: root.shell.fontSans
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
                        color: modelData.connected ? root.shell.colSecondary : root.shell.colMuted
                        font.family: root.shell.fontSans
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
