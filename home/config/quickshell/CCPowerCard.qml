import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower

Rectangle {
    id: root
    required property var shell

    Layout.fillWidth: true
    implicitHeight: pwrCol.implicitHeight + 28
    radius: shell.radiusCard
    color: shell.colGlassSubtle
    border.width: 1
    border.color: shell.colOutline

    ColumnLayout {
        id: pwrCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        RowLayout {
            visible: root.shell.hasBattery
            Layout.fillWidth: true
            Text {
                text: root.shell.batterySummary
                color: root.shell.colPrimary
                font.family: root.shell.fontMono
                font.pixelSize: 15
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.shell.batteryDetailText
                color: root.shell.colMuted
                font.family: root.shell.fontSans
                font.pixelSize: 13
            }
        }

        // 3-way Power Profile selector
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: PowerProfiles.hasPerformanceProfile
                    ? [
                        { id: PowerProfile.PowerSaver, label: "Saver", icon: "󰌪" },
                        { id: PowerProfile.Balanced, label: "Balanced", icon: "󰾅" },
                        { id: PowerProfile.Performance, label: "Perf", icon: "󰓅" }
                    ]
                    : [
                        { id: PowerProfile.PowerSaver, label: "Saver", icon: "󰌪" },
                        { id: PowerProfile.Balanced, label: "Balanced", icon: "󰾅" }
                    ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isSel: PowerProfiles.profile === modelData.id
                    Layout.fillWidth: true
                    height: 38
                    radius: 9
                    color: isSel
                        ? root.shell.colPrimary
                        : profArea.containsMouse ? root.shell.colContainerHigh : Qt.rgba(root.shell.colContainerHigh.r, root.shell.colContainerHigh.g, root.shell.colContainerHigh.b, 0.55)

                    Text {
                        anchors.centerIn: parent
                        text: modelData.icon + " " + modelData.label
                        color: isSel ? root.shell.colOnPrimary : root.shell.colText
                        font.family: root.shell.fontMono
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
