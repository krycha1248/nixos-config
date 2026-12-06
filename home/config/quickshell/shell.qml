import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: shell

    property date now: new Date()
    property var palette: ({})
    property var wallpapers: []
    property bool topBright: false
    property bool pickerOpen: false

    // Desktop clock colors (adapt to brightness directly behind the clock)
    property color clockColor: topBright
        ? (palette.on_surface_light || "#1a1c19")
        : (palette.on_surface_dark || "#cdd6f4")

    property color dateColor: topBright
        ? (palette.on_surface_variant_light || "#42493f")
        : (palette.on_surface_variant_dark || "#a6adc8")

    property color shadowColor: topBright
        ? Qt.rgba(1, 1, 1, 0.45)
        : Qt.rgba(0, 0, 0, 0.45)

    // Picker UI colors (follow system light/dark Material You theme)
    property color colSurface: palette.surface || "#181825"
    property color colContainer: palette.surface_container || "#1e1e2e"
    property color colContainerHigh: palette.surface_container_high || "#313244"
    property color colPrimary: palette.primary || "#89b4fa"
    property color colOnPrimary: palette.on_primary || "#11111b"
    property color colText: palette.on_surface || "#cdd6f4"
    property color colMuted: palette.on_surface_variant || "#a6adc8"
    property color colOutline: palette.outline_variant || "#45475a"

    function applyWallpaper(path) {
        if (!path)
            return
        shell.pickerOpen = false
        Quickshell.execDetached(["set-wallpaper", path])
    }

    IpcHandler {
        target: "shell"

        function togglePicker(): void {
            if (!shell.pickerOpen) {
                themeFile.reload()
                listFile.reload()
            }
            shell.pickerOpen = !shell.pickerOpen
        }

        function reloadTheme(): void {
            themeFile.reload()
            modeFile.reload()
        }
    }

    FileView {
        id: themeFile

        path: Quickshell.env("HOME") + "/.cache/matugen/quickshell.json"
        watchChanges: true

        function loadPalette() {
            try {
                const parsed = JSON.parse(themeFile.text())
                if (parsed)
                    shell.palette = parsed
            } catch (e) {}
        }

        onLoaded: loadPalette()
        onFileChanged: reload()
    }

    FileView {
        id: modeFile

        path: Quickshell.env("HOME") + "/.cache/matugen/quickshell-mode.json"
        watchChanges: true

        function loadMode() {
            try {
                const parsed = JSON.parse(modeFile.text())
                if (parsed && typeof parsed.top_bright === "boolean")
                    shell.topBright = parsed.top_bright
            } catch (e) {}
        }

        onLoaded: loadMode()
        onFileChanged: reload()
    }

    FileView {
        id: listFile

        path: Quickshell.env("HOME") + "/.cache/matugen/wallpapers.json"

        onLoaded: {
            try {
                const parsed = JSON.parse(listFile.text())
                if (Array.isArray(parsed))
                    shell.wallpapers = parsed
            } catch (e) {}
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: shell.now = new Date()
    }

    // Desktop clock on all screens
    Variants {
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

                text: Qt.formatTime(shell.now, "HH:mm:ss")

                color: shell.clockColor
                style: Text.Raised
                styleColor: shell.shadowColor

                font {
                    family: "CodeNewRoman Nerd Font Mono"
                    pixelSize: root.height * 0.11
                    weight: Font.Normal
                }

                Text {
                    id: date

                    anchors {
                        top: parent.bottom
                        horizontalCenter: parent.horizontalCenter
                        topMargin: root.height * 0.01
                    }

                    text: Qt.formatDate(shell.now, "dddd, d MMMM")

                    color: shell.dateColor
                    style: Text.Raised
                    styleColor: shell.shadowColor

                    font {
                        family: "Inter"
                        pixelSize: root.height * 0.027
                        weight: Font.Normal
                    }
                }
            }
        }
    }

    // On-demand wallpaper picker overlay (SUPER + W)
    LazyLoader {
        active: shell.pickerOpen

        PanelWindow {
            id: overlay

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: Qt.rgba(0, 0, 0, 0.48)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-picker"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            MouseArea {
                anchors.fill: parent
                onClicked: shell.pickerOpen = false
            }

            Rectangle {
                id: panel

                width: Math.min(overlay.width - 80, 940)
                height: Math.min(overlay.height - 80, 640)
                anchors.centerIn: parent

                radius: 16
                color: shell.colSurface
                border.color: shell.colPrimary
                border.width: 2

                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "Wallpapers"
                            color: shell.colText
                            font.family: "Inter"
                            font.pixelSize: 18
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "← ↑ ↓ →  •  Enter  •  Esc"
                            color: shell.colMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            visible: shell.wallpapers.length === 0
                            text: "No wallpapers found in ~/Pictures/Wallpapers or ~/.config/wallpapers"
                            color: shell.colMuted
                            font.family: "Inter"
                            font.pixelSize: 14
                        }

                        GridView {
                            id: grid

                            anchors.fill: parent
                            clip: true
                            focus: true

                            property int columns: Math.max(1, Math.floor(width / 280))
                            cellWidth: Math.floor(width / columns)
                            cellHeight: Math.round(cellWidth * 0.66)

                            model: shell.wallpapers

                            function selectActive() {
                                const activeIdx = shell.wallpapers.findIndex(w => w.current)
                                if (activeIdx >= 0)
                                    currentIndex = activeIdx
                            }

                            Component.onCompleted: {
                                selectActive()
                                forceActiveFocus()
                            }

                            onModelChanged: selectActive()

                            Keys.onEscapePressed: shell.pickerOpen = false
                            Keys.onReturnPressed: {
                                if (currentIndex >= 0 && currentIndex < shell.wallpapers.length)
                                    shell.applyWallpaper(shell.wallpapers[currentIndex].path)
                            }
                            Keys.onEnterPressed: {
                                if (currentIndex >= 0 && currentIndex < shell.wallpapers.length)
                                    shell.applyWallpaper(shell.wallpapers[currentIndex].path)
                            }
                            Keys.onLeftPressed: moveCurrentIndexLeft()
                            Keys.onRightPressed: moveCurrentIndexRight()
                            Keys.onUpPressed: moveCurrentIndexUp()
                            Keys.onDownPressed: moveCurrentIndexDown()

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                            }

                            delegate: Item {
                                required property var modelData
                                required property int index

                                width: grid.cellWidth
                                height: grid.cellHeight

                                readonly property bool isSelected: grid.currentIndex === index

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    radius: 12
                                    color: isSelected ? shell.colContainerHigh : shell.colContainer
                                    border.color: isSelected ? shell.colPrimary : shell.colOutline
                                    border.width: isSelected ? 2 : 1

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: 6
                                            color: shell.colSurface
                                            clip: true

                                            Image {
                                                anchors.fill: parent
                                                source: "file://" + modelData.path
                                                sourceSize.width: 520
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                smooth: true
                                            }

                                            Rectangle {
                                                visible: !!modelData.current
                                                anchors.top: parent.top
                                                anchors.right: parent.right
                                                anchors.margins: 6
                                                radius: 6
                                                color: shell.colPrimary
                                                implicitWidth: activeLabel.implicitWidth + 12
                                                implicitHeight: activeLabel.implicitHeight + 4

                                                Text {
                                                    id: activeLabel
                                                    anchors.centerIn: parent
                                                    text: "Active"
                                                    color: shell.colOnPrimary
                                                    font.family: "Inter"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: isSelected ? shell.colPrimary : shell.colText
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: grid.currentIndex = index
                                        onClicked: shell.applyWallpaper(modelData.path)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
