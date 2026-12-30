import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var shell

    Layout.fillWidth: true
    spacing: 10

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: "Notifications (" + root.shell.notificationHistory.length + ")"
            color: root.shell.colText
            font.family: root.shell.fontSans
            font.pixelSize: 15
            font.bold: true
        }
        Rectangle {
            visible: root.shell.notificationHistory.length > 0
            height: 28
            implicitWidth: clrTxt.implicitWidth + 16
            radius: 7
            color: clrArea.containsMouse ? root.shell.colError : root.shell.colGlassSubtle
            Text {
                id: clrTxt
                anchors.centerIn: parent
                text: "Clear all"
                color: clrArea.containsMouse ? root.shell.colOnPrimary : root.shell.colText
                font.family: root.shell.fontSans
                font.pixelSize: 13
            }
            MouseArea {
                id: clrArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.shell.clearHistory()
            }
        }
    }

    Rectangle {
        visible: root.shell.notificationHistory.length === 0
        Layout.fillWidth: true
        height: 74
        radius: root.shell.radiusCard
        color: root.shell.colGlassSubtle

        Text {
            anchors.centerIn: parent
            text: root.shell.dndEnabled ? "Do Not Disturb is enabled" : "No recent notifications"
            color: root.shell.colMuted
            font.family: root.shell.fontSans
            font.pixelSize: 14
        }
    }

    Repeater {
        model: root.shell.notificationHistory
        delegate: Rectangle {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            implicitHeight: hRow.implicitHeight + 24
            radius: root.shell.radiusCard
            color: root.shell.colGlassSubtle
            border.width: 1
            border.color: root.shell.colOutline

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
                        colorizationColor: root.shell.colPrimary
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
                            color: root.shell.colText
                            font.family: root.shell.fontSans
                            font.pixelSize: 15
                            font.bold: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        Text {
                            text: modelData.time || ""
                            color: root.shell.colMuted
                            font.family: root.shell.fontMono
                            font.pixelSize: 12
                        }
                    }

                    Text {
                        visible: !!(modelData.body && modelData.body.length > 0)
                        Layout.fillWidth: true
                        text: modelData.body || ""
                        color: root.shell.colMuted
                        font.family: root.shell.fontSans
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
                    color: rmArea.containsMouse ? root.shell.colContainerHigh : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.shell.colMuted
                        font.pixelSize: 18
                    }
                    MouseArea {
                        id: rmArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.shell.removeHistoryAt(index)
                    }
                }
            }
        }
    }
}
