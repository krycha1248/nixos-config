import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire

Rectangle {
    id: root
    required property var shell
    required property var sinks
    required property var sources
    required property var cardProfiles
    readonly property bool multiCardProfiles: {
        let firstId = -1
        for (let i = 0; i < cardProfiles.length; i++) {
            const cid = cardProfiles[i].cardId
            if (firstId < 0)
                firstId = cid
            else if (cid !== firstId)
                return true
        }
        return false
    }

    signal selectProfile(int cardId, int profileIndex)

    visible: shell.ccSection === "audio"
    Layout.fillWidth: true
    implicitHeight: audioDevCol.implicitHeight + 20
    radius: shell.radiusCard
    color: shell.colGlassSubtle
    border.width: 1
    border.color: shell.colOutline

    ColumnLayout {
        id: audioDevCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 6

        Text {
            text: "Output Devices"
            color: root.shell.colPrimary
            font.family: root.shell.fontSans
            font.pixelSize: 12
            font.bold: true
        }

        Repeater {
            model: root.sinks
            delegate: Rectangle {
                required property var modelData
                readonly property bool isDef: !!(Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.id === modelData.id)
                Layout.fillWidth: true
                height: 32
                radius: 8
                color: isDef
                    ? Qt.rgba(root.shell.colPrimary.r, root.shell.colPrimary.g, root.shell.colPrimary.b, 0.22)
                    : sinkArea.containsMouse ? root.shell.colContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    Text {
                        text: isDef ? "󰄬" : "󰓃"
                        color: isDef ? root.shell.colPrimary : root.shell.colMuted
                        font.family: root.shell.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.description || modelData.nickname || modelData.name
                        color: root.shell.colText
                        font.family: root.shell.fontSans
                        font.pixelSize: 12
                        font.bold: isDef
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: sinkArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Pipewire.preferredDefaultAudioSink = modelData
                }
            }
        }

        Text {
            visible: root.sources.length > 0
            Layout.topMargin: 4
            text: "Input Devices"
            color: root.shell.colSecondary
            font.family: root.shell.fontSans
            font.pixelSize: 12
            font.bold: true
        }

        Repeater {
            model: root.sources
            delegate: Rectangle {
                required property var modelData
                readonly property bool isDef: !!(Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.id === modelData.id)
                Layout.fillWidth: true
                height: 32
                radius: 8
                color: isDef
                    ? Qt.rgba(root.shell.colSecondary.r, root.shell.colSecondary.g, root.shell.colSecondary.b, 0.22)
                    : srcArea.containsMouse ? root.shell.colContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    Text {
                        text: isDef ? "󰄬" : ""
                        color: isDef ? root.shell.colSecondary : root.shell.colMuted
                        font.family: root.shell.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.description || modelData.nickname || modelData.name
                        color: root.shell.colText
                        font.family: root.shell.fontSans
                        font.pixelSize: 12
                        font.bold: isDef
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: srcArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Pipewire.preferredDefaultAudioSource = modelData
                }
            }
        }

        Text {
            visible: root.cardProfiles.length > 1
            Layout.topMargin: 4
            text: "Audio Profile"
            color: root.shell.colPrimary
            font.family: root.shell.fontSans
            font.pixelSize: 12
            font.bold: true
        }

        Repeater {
            model: root.cardProfiles.length > 1 ? root.cardProfiles : []
            delegate: Rectangle {
                required property var modelData
                readonly property bool isAct: !!modelData.active
                Layout.fillWidth: true
                height: 32
                radius: 8
                color: isAct
                    ? Qt.rgba(root.shell.colPrimary.r, root.shell.colPrimary.g, root.shell.colPrimary.b, 0.22)
                    : profArea.containsMouse ? root.shell.colContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    Text {
                        text: isAct ? "󰄬" : (modelData.name.indexOf("hdmi") !== -1 ? "󰍹" : "󰓃")
                        color: isAct ? root.shell.colPrimary : root.shell.colMuted
                        font.family: root.shell.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        Layout.fillWidth: true
                        text: (root.multiCardProfiles && modelData.cardName)
                            ? (modelData.cardName + " — " + (modelData.description || modelData.name))
                            : (modelData.description || modelData.name)
                        color: root.shell.colText
                        font.family: root.shell.fontSans
                        font.pixelSize: 12
                        font.bold: isAct
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: profArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectProfile(modelData.cardId, modelData.index)
                }
            }
        }
    }
}
