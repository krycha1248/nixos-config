import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: emojiLoader
    required property var shell

    active: shell.activePopup === "emoji"

    PanelWindow {
        id: emojiWin

        screen: emojiLoader.shell.activePopupScreen || emojiLoader.shell.focusedScreen()

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell-modal"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        property string query: ""

        readonly property var emojiList: [
            // Smileys & Emotions
            { e: "😀", n: "grinning smile usmiech happy" },
            { e: "😄", n: "smile laugh radosc happy" },
            { e: "😁", n: "beaming grin zeby smile" },
            { e: "😂", n: "joy tears laugh smiech lol xd" },
            { e: "🤣", n: "rofl floor laugh smiech xd" },
            { e: "😊", n: "blush warm smile usmiech" },
            { e: "😉", n: "wink oczko mrugniecie" },
            { e: "😍", n: "heart eyes love zakochany" },
            { e: "🥰", n: "smiling hearts love kochanie" },
            { e: "😘", n: "kiss buziak calus" },
            { e: "😎", n: "cool sunglasses okulary" },
            { e: "🤓", n: "nerd geek okulary" },
            { e: "🤔", n: "thinking mysli hmm" },
            { e: "🤨", n: "raised eyebrow podejrzliwy" },
            { e: "😐", n: "neutral poker face" },
            { e: "🙄", n: "eye roll przewraca oczami" },
            { e: "😏", n: "smirk usmieszek" },
            { e: "😮", n: "surprised wow zdziwiony" },
            { e: "🤯", n: "mind blown eksplozja wow" },
            { e: "😳", n: "flushed zawstydzony" },
            { e: "🥺", n: "pleading prosze smutny" },
            { e: "😢", n: "cry sad placz smutek" },
            { e: "😭", n: "sob loud cry placz" },
            { e: "😤", n: "triumph huff zly" },
            { e: "😠", n: "angry zly wsciekly" },
            { e: "🤬", n: "cursing wsciekly przeklenstwo" },
            { e: "😱", n: "scream shock strach" },
            { e: "😴", n: "sleep zzz zmeczony sen" },
            { e: "🥱", n: "yawn ziewanie zmeczony" },
            { e: "🤒", n: "sick chory goraczka" },
            { e: "🤮", n: "vomit ble" },
            { e: "🥳", n: "party impreza urodziny" },
            { e: "🫠", n: "melting topnieje" },
            { e: "🫡", n: "salute salut tak jest" },
            { e: "🤫", n: "shush cicho sekret" },
            { e: "🤡", n: "clown klaun" },
            { e: "💀", n: "skull czaszka dead martwy" },
            { e: "👻", n: "ghost duch" },
            { e: "🤖", n: "robot bot ai" },
            { e: "💩", n: "poop kupa" },

            // Gestures & People
            { e: "👍", n: "thumbs up ok spoko kciuk" },
            { e: "👎", n: "thumbs down nie kciuk" },
            { e: "👌", n: "ok hand dobrze idealnie" },
            { e: "✌️", n: "peace victory pokoj" },
            { e: "🤞", n: "crossed fingers kciuki powodzenia" },
            { e: "🤘", n: "rock metal" },
            { e: "👏", n: "clap brawa oklaski" },
            { e: "🙌", n: "raising hands hura super" },
            { e: "🙏", n: "pray thanks dzieki prosze" },
            { e: "🤝", n: "handshake zgoda umowa" },
            { e: "👋", n: "wave czesc hej pa" },
            { e: "💪", n: "muscle strong sila" },
            { e: "👀", n: "eyes oczy patrze look" },
            { e: "🧠", n: "brain mozg pomysl" },
            { e: "🤷", n: "shrug nie wiem wzruszenie" },
            { e: "🤦", n: "facepalm" },

            // Hearts & Symbols
            { e: "❤️", n: "red heart serce milosc love" },
            { e: "🧡", n: "orange heart serce" },
            { e: "💛", n: "yellow heart serce" },
            { e: "💚", n: "green heart serce" },
            { e: "💙", n: "blue heart serce" },
            { e: "💜", n: "purple heart serce" },
            { e: "🖤", n: "black heart serce" },
            { e: "🤍", n: "white heart serce" },
            { e: "💔", n: "broken heart zlamane serce" },
            { e: "🔥", n: "fire ogien hot lit" },
            { e: "✨", n: "sparkles gwiazdki magia" },
            { e: "⭐", n: "star gwiazda" },
            { e: "🌟", n: "glowing star gwiazda" },
            { e: "⚡", n: "zap lightning blyskawica szybko" },
            { e: "💥", n: "boom explosion wybuch" },
            { e: "💯", n: "100 hundred sto procent" },
            { e: "✅", n: "check mark done gotowe ok tak" },
            { e: "❌", n: "cross x wrong nie blad" },
            { e: "⚠️", n: "warning uwaga ostrzezenie" },
            { e: "❗", n: "exclamation wykrzyknik wazne" },
            { e: "❓", n: "question pytanie" },
            { e: "ℹ️", n: "info informacja" },
            { e: "🚫", n: "prohibited zakaz stop" },
            { e: "♻️", n: "recycle recykling" },
            { e: "🔒", n: "lock klodka bezpieczne" },
            { e: "🔓", n: "unlock otwarte" },
            { e: "🔑", n: "key klucz" },
            { e: "🔔", n: "bell dzwonek powiadomienie" },
            { e: "🔕", n: "muted bell wyciszone" },
            { e: "➡️", n: "arrow right strzalka prawo" },
            { e: "⬅️", n: "arrow left strzalka lewo" },
            { e: "⬆️", n: "arrow up strzalka gora" },
            { e: "⬇️", n: "arrow down strzalka dol" },
            { e: "🔄", n: "refresh reload odswiez" },

            // Tech, Dev & Work
            { e: "💻", n: "laptop computer komputer kod" },
            { e: "🖥️", n: "desktop monitor ekran" },
            { e: "⌨️", n: "keyboard klawiatura" },
            { e: "🖱️", n: "mouse myszka" },
            { e: "📱", n: "phone telefon smartfon" },
            { e: "🐛", n: "bug robak blad" },
            { e: "🛠️", n: "tools narzedzia naprawa" },
            { e: "⚙️", n: "gear settings ustawienia" },
            { e: "🧪", n: "test tube eksperyment" },
            { e: "📦", n: "package paczka build" },
            { e: "🚀", n: "rocket rakieta deploy start" },
            { e: "📁", n: "folder katalog" },
            { e: "📄", n: "document plik dokument" },
            { e: "📝", n: "memo note notatka" },
            { e: "📌", n: "pin przypiete" },
            { e: "📎", n: "paperclip zalacznik" },
            { e: "🔗", n: "link lacze url" },
            { e: "🔍", n: "search lupa szukaj" },
            { e: "📊", n: "chart wykres statystyki" },
            { e: "📅", n: "calendar kalendarz data" },
            { e: "⏰", n: "alarm clock czas budzik" },
            { e: "⏳", n: "hourglass klepsydra czekaj" },
            { e: "💡", n: "bulb idea pomysl" },
            { e: "🎯", n: "target cel trafione" },
            { e: "🏆", n: "trophy puchar wygrana" },
            { e: "🎉", n: "tada confetti gratulacje sukces" },
            { e: "🎈", n: "balloon balon" },
            { e: "🎁", n: "gift prezent" },
            { e: "🎵", n: "music nuta muzyka" },
            { e: "🎧", n: "headphones sluchawki" },
            { e: "🎮", n: "gamepad gry gaming" },
            { e: "📷", n: "camera aparat zdjecie" },
            { e: "🎬", n: "clapper video film" },
            { e: "📧", n: "email mail poczta" },
            { e: "💬", n: "speech bubble wiadomosc czat" },

            // Food, Drink & Nature
            { e: "☕", n: "coffee kawa" },
            { e: "🍵", n: "tea herbata" },
            { e: "🍺", n: "beer piwo" },
            { e: "🍻", n: "cheers piwa zdrowie" },
            { e: "🍷", n: "wine wino" },
            { e: "🍕", n: "pizza jedzenie" },
            { e: "🍔", n: "burger jedzenie" },
            { e: "🍟", n: "fries frytki" },
            { e: "🌮", n: "taco" },
            { e: "🍜", n: "ramen zupa" },
            { e: "🍰", n: "cake ciasto tort" },
            { e: "🍫", n: "chocolate czekolada" },
            { e: "☀️", n: "sun slonce dzien" },
            { e: "🌙", n: "moon ksiezyc noc" },
            { e: "☁️", n: "cloud chmura" },
            { e: "🌧️", n: "rain deszcz" },
            { e: "❄️", n: "snowflake snieg zima nix" },
            { e: "🌈", n: "rainbow tecza" },
            { e: "🌿", n: "leaf lisc natura" },
            { e: "🌸", n: "blossom kwiat" },
            { e: "🐱", n: "cat kot" },
            { e: "🐶", n: "dog pies" },
            { e: "🐧", n: "penguin pingwin linux" },
            { e: "🦊", n: "fox lis" },

            // Travel & Flags
            { e: "🏠", n: "house home dom" },
            { e: "🚗", n: "car auto samochod" },
            { e: "✈️", n: "airplane samolot podroz" },
            { e: "🌍", n: "earth globe swiat ziemia" },
            { e: "🇵🇱", n: "poland polska flaga pl" },
            { e: "🇪🇺", n: "eu europe unia flaga" },
            { e: "🇬🇧", n: "uk britain anglia flaga" },
            { e: "🇺🇸", n: "usa america stany flaga" },
            { e: "🇩🇪", n: "germany niemcy flaga" }
        ]

        readonly property var filteredEmojis: {
            const q = query.trim().toLowerCase()
            if (q.length === 0)
                return emojiList
            const out = []
            for (let i = 0; i < emojiList.length; i++) {
                const it = emojiList[i]
                if (it.n.indexOf(q) !== -1 || it.e === q)
                    out.push(it)
            }
            return out
        }

        function copyEmoji(item) {
            if (!item)
                return
            emojiLoader.shell.closePopups()
            Quickshell.execDetached(["wl-copy", "--", item.e])
        }

        function copyCurrent() {
            const list = filteredEmojis
            if (list.length === 0)
                return
            const idx = Math.max(0, Math.min(emojiGrid.currentIndex, list.length - 1))
            copyEmoji(list[idx])
        }

        function moveGrid(delta) {
            const count = filteredEmojis.length
            if (count <= 0)
                return
            emojiGrid.lockKeyboard()
            let next = emojiGrid.currentIndex + delta
            if (next < 0)
                next = count - 1
            else if (next >= count)
                next = 0
            emojiGrid.currentIndex = next
            emojiGrid.positionViewAtIndex(next, GridView.Contain)
        }

        implicitWidth: 492
        implicitHeight: 420

        Rectangle {
            id: emojiCard
            anchors.fill: parent
            anchors.margins: 1
            radius: emojiLoader.shell.radiusModal
            color: emojiLoader.shell.colGlass

            HyprBorder {
                shell: emojiLoader.shell
                radius: emojiLoader.shell.radiusModal
            }

            Timer {
                id: emojiOpenSettle
                interval: 80
                running: true
            }

            HoverHandler {
                onPointChanged: {
                    const p = point.position
                    if (emojiGrid.lastMouseX < 0) {
                        emojiGrid.lastMouseX = p.x
                        emojiGrid.lastMouseY = p.y
                        if (emojiOpenSettle.running) {
                            emojiGrid.parkedIndex = emojiGrid.indexUnder(p.x, p.y)
                            return
                        }
                    } else {
                        if (Math.abs(p.x - emojiGrid.lastMouseX) < 2 && Math.abs(p.y - emojiGrid.lastMouseY) < 2)
                            return
                        emojiGrid.lastMouseX = p.x
                        emojiGrid.lastMouseY = p.y
                    }
                    const idx = emojiGrid.indexUnder(p.x, p.y)
                    if (idx < 0)
                        return
                    if (emojiGrid.keyboardMode) {
                        if (idx === emojiGrid.parkedIndex)
                            return
                        emojiGrid.keyboardMode = false
                    }
                    if (emojiGrid.currentIndex !== idx)
                        emojiGrid.currentIndex = idx
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Search bar
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: "󰞅"
                            color: emojiLoader.shell.colPrimary
                            font.family: emojiLoader.shell.fontMono
                            font.pixelSize: 20
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: searchInput.text.length === 0
                                text: "Search emoji (EN / PL)..."
                                color: emojiLoader.shell.colMuted
                                font.family: emojiLoader.shell.fontSans
                                font.pixelSize: 17
                            }

                            TextInput {
                                id: searchInput
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                color: emojiLoader.shell.colText
                                selectionColor: emojiLoader.shell.colPrimary
                                selectedTextColor: emojiLoader.shell.colOnPrimary
                                font.family: emojiLoader.shell.fontSans
                                font.pixelSize: 17
                                clip: true
                                focus: true

                                Component.onCompleted: forceActiveFocus()

                                onTextChanged: {
                                    emojiWin.query = text
                                    emojiGrid.lockKeyboard()
                                    emojiGrid.currentIndex = 0
                                    emojiGrid.positionViewAtBeginning()
                                }

                                Keys.onEscapePressed: emojiLoader.shell.closePopups()
                                Keys.onReturnPressed: emojiWin.copyCurrent()
                                Keys.onEnterPressed: emojiWin.copyCurrent()
                                Keys.onLeftPressed: event => {
                                    if (searchInput.text.length === 0) {
                                        emojiWin.moveGrid(-1)
                                        event.accepted = true
                                    }
                                }
                                Keys.onRightPressed: event => {
                                    if (searchInput.text.length === 0) {
                                        emojiWin.moveGrid(1)
                                        event.accepted = true
                                    }
                                }
                                Keys.onUpPressed: emojiWin.moveGrid(-8)
                                Keys.onDownPressed: emojiWin.moveGrid(8)
                                Keys.onTabPressed: event => {
                                    emojiWin.moveGrid(1)
                                    event.accepted = true
                                }
                                Keys.onBacktabPressed: event => {
                                    emojiWin.moveGrid(-1)
                                    event.accepted = true
                                }
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
                                        searchInput.text = ""
                                        event.accepted = true
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(emojiLoader.shell.colOutline.r, emojiLoader.shell.colOutline.g, emojiLoader.shell.colOutline.b, 0.45)
                }

                // Grid
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 8

                    Text {
                        visible: emojiWin.filteredEmojis.length === 0
                        anchors.centerIn: parent
                        text: "No matching emojis"
                        color: emojiLoader.shell.colMuted
                        font.family: emojiLoader.shell.fontSans
                        font.pixelSize: 15
                    }

                    GridView {
                        id: emojiGrid
                        visible: emojiWin.filteredEmojis.length > 0
                        anchors.fill: parent
                        clip: true
                        cellWidth: Math.floor(width / 8)
                        cellHeight: 54
                        currentIndex: 0
                        property real lastMouseX: -1
                        property real lastMouseY: -1
                        property int parkedIndex: -1
                        property bool keyboardMode: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: emojiWin.filteredEmojis

                        function indexUnder(rootX, rootY) {
                            if (rootX < 0 || rootY < 0)
                                return -1
                            const local = mapFromItem(emojiCard, rootX, rootY)
                            if (local.x < 0 || local.y < 0 || local.x >= width || local.y >= height)
                                return -1
                            return indexAt(local.x + contentX, local.y + contentY)
                        }

                        function lockKeyboard() {
                            keyboardMode = true
                            parkedIndex = indexUnder(lastMouseX, lastMouseY)
                        }

                        onContentYChanged: {
                            if (keyboardMode && lastMouseX >= 0)
                                parkedIndex = indexUnder(lastMouseX, lastMouseY)
                        }

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                        }

                        delegate: Item {
                            id: cellWrap
                            required property var modelData
                            required property int index

                            readonly property bool isCurrent: emojiGrid.currentIndex === index

                            width: emojiGrid.cellWidth
                            height: emojiGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: 10
                                color: cellWrap.isCurrent
                                    ? Qt.rgba(emojiLoader.shell.colPrimary.r, emojiLoader.shell.colPrimary.g, emojiLoader.shell.colPrimary.b, 0.24)
                                    : "transparent"
                                border.width: cellWrap.isCurrent ? 1 : 0
                                border.color: emojiLoader.shell.colPrimary

                                Text {
                                    anchors.centerIn: parent
                                    text: cellWrap.modelData.e
                                    font.family: emojiLoader.shell.fontEmoji
                                    font.pixelSize: 26
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: false
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: emojiWin.copyEmoji(cellWrap.modelData)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(emojiLoader.shell.colOutline.r, emojiLoader.shell.colOutline.g, emojiLoader.shell.colOutline.b, 0.45)
                }

                // Footer preview
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 8

                        readonly property var cur: {
                            const list = emojiWin.filteredEmojis
                            if (list.length === 0)
                                return null
                            const idx = Math.max(0, Math.min(emojiGrid.currentIndex, list.length - 1))
                            return list[idx]
                        }

                        Text {
                            text: parent.cur ? parent.cur.e : ""
                            font.family: emojiLoader.shell.fontEmoji
                            font.pixelSize: 16
                        }

                        Text {
                            Layout.fillWidth: true
                            text: parent.cur ? parent.cur.n : ""
                            color: emojiLoader.shell.colMuted
                            font.family: emojiLoader.shell.fontSans
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "Enter to copy"
                            color: emojiLoader.shell.colMuted
                            font.family: emojiLoader.shell.fontSans
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
