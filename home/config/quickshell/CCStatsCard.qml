import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    required property var shell
    required property int cpuPct
    required property int ramPct
    required property string ramLabel
    required property int cpuTempC

    Layout.fillWidth: true
    implicitHeight: statsRow.implicitHeight + 22
    radius: shell.radiusCard
    color: shell.colGlassSubtle
    border.width: 1
    border.color: shell.colOutline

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
                    color: root.shell.colMuted
                    font.family: root.shell.fontMono
                    font.pixelSize: 12
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.cpuPct + "%"
                    color: root.cpuPct >= 85 ? root.shell.colError : root.shell.colText
                    font.family: root.shell.fontMono
                    font.pixelSize: 12
                    font.bold: true
                }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 3
                color: root.shell.colContainerHigh
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * (root.cpuPct / 100.0)
                    radius: 3
                    color: root.cpuPct >= 85 ? root.shell.colError : root.shell.colPrimary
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
                    color: root.shell.colMuted
                    font.family: root.shell.fontMono
                    font.pixelSize: 12
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.ramLabel || (root.ramPct + "%")
                    color: root.ramPct >= 85 ? root.shell.colError : root.shell.colText
                    font.family: root.shell.fontMono
                    font.pixelSize: 12
                    font.bold: true
                }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 3
                color: root.shell.colContainerHigh
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * (root.ramPct / 100.0)
                    radius: 3
                    color: root.ramPct >= 85 ? root.shell.colError : root.shell.colSecondary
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
                    color: root.cpuTempC >= 80 ? root.shell.colError : root.shell.colTertiary
                    font.family: root.shell.fontMono
                    font.pixelSize: 12
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.cpuTempC > 0 ? (root.cpuTempC + "°C") : "—"
                    color: root.cpuTempC >= 80 ? root.shell.colError : root.shell.colText
                    font.family: root.shell.fontMono
                    font.pixelSize: 12
                    font.bold: true
                }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 3
                color: root.shell.colContainerHigh
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * Math.max(0, Math.min(1, (root.cpuTempC - 25) / 70.0))
                    radius: 3
                    color: root.cpuTempC >= 80 ? root.shell.colError : root.shell.colTertiary
                }
            }
        }
    }
}
