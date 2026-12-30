import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: calLoader
    required property var shell

    active: shell.activePopup === "calendar"

    PanelWindow {
        id: calWin

        property int viewYear: calLoader.shell.now.getFullYear()
        property int viewMonth: calLoader.shell.now.getMonth() // 0..11
        readonly property string todayKey: Qt.formatDate(calLoader.shell.now, "yyyy-MM-dd")

        readonly property var monthCells: {
            const first = new Date(viewYear, viewMonth, 1)
            const startOffset = (first.getDay() + 6) % 7 // Monday = 0
            const daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate()
            const prevDays = new Date(viewYear, viewMonth, 0).getDate()
            const tParts = todayKey.split("-")
            const todayY = Number(tParts[0])
            const todayM = Number(tParts[1]) - 1
            const todayD = Number(tParts[2])
            const cells = []
            for (let i = 0; i < 42; i++) {
                let day, inMonth = true, cellYear = viewYear, cellMonth = viewMonth
                if (i < startOffset) {
                    day = prevDays - startOffset + i + 1
                    inMonth = false
                    cellMonth = viewMonth - 1
                    if (cellMonth < 0) { cellMonth = 11; cellYear -= 1 }
                } else if (i >= startOffset + daysInMonth) {
                    day = i - startOffset - daysInMonth + 1
                    inMonth = false
                    cellMonth = viewMonth + 1
                    if (cellMonth > 11) { cellMonth = 0; cellYear += 1 }
                } else {
                    day = i - startOffset + 1
                }
                const isToday = inMonth
                    && cellYear === todayY
                    && cellMonth === todayM
                    && day === todayD
                cells.push({ day: day, inMonth: inMonth, isToday: isToday })
            }
            return cells
        }

        function prevMonth() {
            if (viewMonth === 0) { viewMonth = 11; viewYear -= 1 }
            else viewMonth -= 1
        }

        function nextMonth() {
            if (viewMonth === 11) { viewMonth = 0; viewYear += 1 }
            else viewMonth += 1
        }

        function goToday() {
            viewYear = calLoader.shell.now.getFullYear()
            viewMonth = calLoader.shell.now.getMonth()
        }

        screen: calLoader.shell.activePopupScreen || calLoader.shell.focusedScreen()

        anchors {
            top: true
        }

        margins {
            top: 10
        }

        implicitWidth: 372
        implicitHeight: calCol.implicitHeight + 38
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: calLoader.shell.radiusPanel
            color: calLoader.shell.colGlass

            HyprBorder {
                shell: calLoader.shell
                radius: calLoader.shell.radiusPanel
            }

            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onEscapePressed: calLoader.shell.closePopups()
            Keys.onLeftPressed: calWin.prevMonth()
            Keys.onRightPressed: calWin.nextMonth()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_T) {
                    calWin.goToday()
                    event.accepted = true
                }
            }

            ColumnLayout {
                id: calCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 14

                // Header: Today date + nav
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: Qt.formatDate(new Date(calWin.viewYear, calWin.viewMonth, 1), "MMMM yyyy")
                        color: calLoader.shell.colPrimary
                        font.family: calLoader.shell.fontSans
                        font.pixelSize: 18
                        font.bold: true
                        font.capitalization: Font.Capitalize
                    }

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 8
                        color: prevMonArea.containsMouse ? calLoader.shell.colContainerHigh : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "‹"
                            color: calLoader.shell.colText
                            font.pixelSize: 20
                        }
                        MouseArea {
                            id: prevMonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.prevMonth()
                        }
                    }

                    Rectangle {
                        height: 32
                        width: todayBtnTxt.implicitWidth + 18
                        radius: 8
                        color: todayBtnArea.containsMouse ? calLoader.shell.colPrimary : calLoader.shell.colGlassSubtle
                        Text {
                            id: todayBtnTxt
                            anchors.centerIn: parent
                            text: "Today"
                            color: todayBtnArea.containsMouse ? calLoader.shell.colOnPrimary : calLoader.shell.colText
                            font.family: calLoader.shell.fontSans
                            font.pixelSize: 13
                            font.bold: true
                        }
                        MouseArea {
                            id: todayBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.goToday()
                        }
                    }

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 8
                        color: nextMonArea.containsMouse ? calLoader.shell.colContainerHigh : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "›"
                            color: calLoader.shell.colText
                            font.pixelSize: 20
                        }
                        MouseArea {
                            id: nextMonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.nextMonth()
                        }
                    }
                }

                // Weekday labels
                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    rowSpacing: 5
                    columnSpacing: 5

                    Repeater {
                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                        delegate: Text {
                            required property string modelData
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: calLoader.shell.colSecondary
                            font.family: calLoader.shell.fontMono
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }

                    Repeater {
                        model: calWin.monthCells
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 9
                            color: modelData.isToday
                                ? calLoader.shell.colPrimary
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: String(modelData.day)
                                color: modelData.isToday
                                    ? calLoader.shell.colOnPrimary
                                    : modelData.inMonth
                                        ? calLoader.shell.colText
                                        : Qt.rgba(calLoader.shell.colMuted.r, calLoader.shell.colMuted.g, calLoader.shell.colMuted.b, 0.45)
                                font.family: calLoader.shell.fontMono
                                font.pixelSize: 15
                                font.bold: modelData.isToday
                            }
                        }
                    }
                }
            }
        }
    }
}
