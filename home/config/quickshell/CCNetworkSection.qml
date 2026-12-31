import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking

Rectangle {
    id: root
    required property var shell
    required property var networks
    property bool hasWifi: true

    visible: shell.ccSection === "network"
    Layout.fillWidth: true
    implicitHeight: wifiCol.implicitHeight + 20
    radius: shell.radiusCard
    color: shell.colGlassSubtle
    border.width: 1
    border.color: shell.colOutline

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
                color: root.shell.colText
                font.family: root.shell.fontSans
                font.pixelSize: 12
                font.bold: true
            }
            Rectangle {
                height: 24
                implicitWidth: nmtuiTxt.implicitWidth + 12
                radius: 6
                color: nmtuiArea.containsMouse ? root.shell.colPrimary : root.shell.colGlassSubtle
                Text {
                    id: nmtuiTxt
                    anchors.centerIn: parent
                    text: "nmtui"
                    color: nmtuiArea.containsMouse ? root.shell.colOnPrimary : root.shell.colText
                    font.family: root.shell.fontMono
                    font.pixelSize: 11
                }
                MouseArea {
                    id: nmtuiArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.shell.closePopups()
                        Quickshell.execDetached(["uwsm", "app", "--", "kitty", "nmtui"])
                    }
                }
            }
        }

        Text {
            visible: !root.hasWifi
            text: "No Wi-Fi adapter"
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 12
        }

        Text {
            visible: root.hasWifi && !Networking.wifiEnabled
            text: "Wi-Fi is turned off"
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 12
        }

        Text {
            visible: root.hasWifi && Networking.wifiEnabled && root.networks.length === 0
            text: "Scanning for networks..."
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 12
        }

        Repeater {
            model: (root.hasWifi && Networking.wifiEnabled) ? root.networks : []
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true
                height: 34
                radius: 8
                color: modelData.connected
                    ? Qt.rgba(root.shell.colPrimary.r, root.shell.colPrimary.g, root.shell.colPrimary.b, 0.22)
                    : wItemArea.containsMouse ? root.shell.colContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        text: root.shell.wifiSignalGlyph(modelData.signalStrength)
                        color: modelData.connected ? root.shell.colPrimary : root.shell.colMuted
                        font.family: root.shell.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.name
                        color: root.shell.colText
                        font.family: root.shell.fontSans
                        font.pixelSize: 12
                        font.bold: modelData.connected
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        text: modelData.connected ? "Connected" : (modelData.known ? "Saved" : "")
                        color: modelData.connected ? root.shell.colPrimary : root.shell.colMuted
                        font.family: root.shell.fontSans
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
                            root.shell.closePopups()
                            Quickshell.execDetached(["uwsm", "app", "--", "kitty", "nmtui"])
                        }
                    }
                }
            }
        }
    }
}
