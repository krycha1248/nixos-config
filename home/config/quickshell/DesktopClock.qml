import QtQuick
import Quickshell
import Quickshell.Wayland

Variants {
    id: clockVariants
    required property var shell

    model: Quickshell.screens

    PanelWindow {
        id: root

        required property var modelData
        screen: modelData

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.namespace: "quickshell-clock"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Text {
            id: clock

            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
                topMargin: root.height * 0.14
            }

            text: Qt.formatTime(clockVariants.shell.now, "HH:mm:ss")

            color: clockVariants.shell.clockColor
            style: Text.Raised
            styleColor: clockVariants.shell.shadowColor

            font {
                family: clockVariants.shell.fontClock
                pixelSize: Math.max(1, Math.round(Math.min(root.height * 0.11, root.width * 0.14)))
                weight: Font.Normal
            }

            Text {
                id: date

                anchors {
                    top: parent.bottom
                    horizontalCenter: parent.horizontalCenter
                    topMargin: root.height * 0.01
                }

                text: Qt.formatDate(clockVariants.shell.now, "dddd, d MMMM")

                color: clockVariants.shell.dateColor
                style: Text.Raised
                styleColor: clockVariants.shell.shadowColor

                font {
                    family: clockVariants.shell.fontSans
                    pixelSize: Math.max(1, Math.round(Math.min(root.height * 0.027, root.width * 0.04)))
                    weight: Font.Normal
                }
            }
        }
    }
}
