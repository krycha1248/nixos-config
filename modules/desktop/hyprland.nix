{
  pkgs,
  ...
}:
let
  cursorTheme = "catppuccin-mocha-dark-cursors";
  # Midpoint between 18 (24px) and 24 (32px) in KWin's SVG cursor renderer:
  # 32 * (21 / 24) = 28px exact integer size, matching Hyprland's visual cursor size.
  cursorSize = 21;

  sddmKcmInputRc = pkgs.writeText "sddm-kcminputrc" ''
    [Mouse]
    cursorTheme=${cursorTheme}
    cursorSize=${toString cursorSize}
  '';

  wallpapersDir = ../../home/config/wallpapers;
  wallpaperFiles = builtins.sort builtins.lessThan (
    builtins.filter
      (f: builtins.match ".*\\.(jpg|jpeg|png|webp|JPG|JPEG|PNG|WEBP)" f != null)
      (builtins.attrNames (builtins.readDir wallpapersDir))
  );
  sddmWallpaperSrc =
    if builtins.pathExists (wallpapersDir + "/wallpaper4.jpg")
    then wallpapersDir + "/wallpaper4.jpg"
    else wallpapersDir + "/${builtins.head wallpaperFiles}";

  # Pre-scale, blur, and dim the login wallpaper
  sddmWallpaper = pkgs.runCommand "sddm-wallpaper.jpg" {
    nativeBuildInputs = [ pkgs.imagemagick ];
  } ''
    magick ${sddmWallpaperSrc} \
      -resize 1920x1080^ -gravity center -extent 1920x1080 \
      -blur 0x12 -modulate 82,100,100 -brightness-contrast 0x-6 \
      -quality 90 $out
  '';

  sddmTheme = pkgs.runCommand "sddm-minimal-theme" { } ''
    themeDir="$out/share/sddm/themes/minimal"
    mkdir -p "$themeDir"

    cat > "$themeDir/metadata.desktop" <<'EOF'
    [SddmGreeterTheme]
    Name=Minimal
    Description=Minimal neutral frosted-glass SDDM theme
    Type=sddm-theme
    Version=1.0
    MainScript=Main.qml
    ConfigFile=theme.conf
    Theme-Id=minimal
    Theme-API=2.0
    QtVersion=6
    EOF

    cat > "$themeDir/theme.conf" <<EOF
    [General]
    Background=${sddmWallpaper}
    EOF

    cat > "$themeDir/Main.qml" <<'EOF'
    import QtQuick 2.15
    import QtQuick.Window 2.15
    import QtQuick.Controls 2.15

    Item {
        id: root
        width: Screen.width
        height: Screen.height

        // Neutral monochrome frosted-glass palette (works with any wallpaper)
        readonly property color colPrimary: "#f2f2f2"
        readonly property color colPrimaryOutline: "#66ffffff"
        readonly property color colSubtleOutline: "#33ffffff"
        readonly property color colSecondary: "#b3ffffff"
        readonly property color colSurfaceInner: "#78121212"
        readonly property color colSurfaceHover: "#a6121212"
        readonly property color colSurfaceSubtle: "#44121212"
        readonly property color colOnSurface: "#f2f2f2"
        readonly property color colOnSurfaceVariant: "#b8b8b8"
        readonly property color colError: "#ff8a80"

        property string currentUser: userModel.lastUser !== "" ? userModel.lastUser : "krystian"
        property int currentSessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
        property string currentSessionName: ""
        property bool isChecking: false
        property bool isFailed: false
        property bool isExiting: false
        property string pendingAction: ""
        property string timeText: Qt.formatTime(new Date(), "HH:mm:ss")
        property string dateText: Qt.formatDate(new Date(), "dddd, d MMMM")

        function doLogin() {
            if (passwordInput.text.length === 0 || isChecking || isExiting)
                return;
            isFailed = false;
            isChecking = true;
            isExiting = true;
            pendingAction = "login";
            exitAnim.start();
        }

        function doPowerAction(action) {
            if (isExiting)
                return;
            if (action === "suspend") {
                sddm.suspend();
                return;
            }
            isExiting = true;
            pendingAction = action;
            exitAnim.start();
        }

        function cycleSession() {
            if (sessionRepeater.count <= 1 || isExiting)
                return;
            currentSessionIndex = (currentSessionIndex + 1) % sessionRepeater.count;
            var item = sessionRepeater.itemAt(currentSessionIndex);
            if (item)
                currentSessionName = item.sessionName;
            passwordInput.forceActiveFocus();
        }

        Timer {
            interval: 1000
            running: true
            repeat: true
            onTriggered: {
                var now = new Date();
                root.timeText = Qt.formatTime(now, "HH:mm:ss");
                root.dateText = Qt.formatDate(now, "dddd, d MMMM");
            }
        }

        // Hidden repeater to read session names cleanly from SDDM's sessionModel
        Repeater {
            id: sessionRepeater
            model: sessionModel
            delegate: Item {
                property string sessionName: name
                Component.onCompleted: {
                    if (index === root.currentSessionIndex || root.currentSessionName === "")
                        root.currentSessionName = name;
                }
            }
        }

        // Pure black base so fade-out matches the DRM handoff and Hyprland's background_color
        Rectangle {
            anchors.fill: parent
            color: "#000000"
        }

        Image {
            id: bgImage
            anchors.fill: parent
            source: config.Background
            fillMode: Image.PreserveAspectCrop
            asynchronous: false
            cache: true
            mipmap: true
            opacity: 0.0
            scale: 1.03
            transformOrigin: Item.Center
        }

        // Smooth entrance / restore animation (boot -> SDDM, or restore after wrong password)
        ParallelAnimation {
            id: enterAnim
            NumberAnimation {
                target: bgImage
                property: "opacity"
                to: 1.0
                duration: 360
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: bgImage
                property: "scale"
                to: 1.0
                duration: 440
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: uiLayer
                property: "opacity"
                to: 1.0
                duration: 380
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: uiLayer
                property: "scale"
                to: 1.0
                duration: 420
                easing.type: Easing.OutCubic
            }
        }

        // Smooth fade-out BEFORE sddm.login() kills the greeter so the full
        // transition plays out smoothly to black before Hyprland takes over DRM.
        ParallelAnimation {
            id: exitAnim
            NumberAnimation {
                target: uiLayer
                property: "opacity"
                to: 0.0
                duration: 240
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: uiLayer
                property: "scale"
                to: 1.04
                duration: 260
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: bgImage
                property: "opacity"
                to: 0.0
                duration: 260
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: bgImage
                property: "scale"
                to: 1.03
                duration: 260
                easing.type: Easing.OutCubic
            }
            onFinished: {
                var act = root.pendingAction;
                root.pendingAction = "";
                if (act === "login")
                    sddm.login(root.currentUser, passwordInput.text, root.currentSessionIndex);
                else if (act === "suspend")
                    sddm.suspend();
                else if (act === "reboot")
                    sddm.reboot();
                else if (act === "power")
                    sddm.powerOff();
            }
        }

        // Wrong-password spring shake animation
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: passwordBox; property: "shakeOffset"; to: -12; duration: 48; easing.type: Easing.InOutQuad }
            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:  12; duration: 56; easing.type: Easing.InOutQuad }
            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:  -8; duration: 52; easing.type: Easing.InOutQuad }
            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:   8; duration: 52; easing.type: Easing.InOutQuad }
            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:  -4; duration: 46; easing.type: Easing.InOutQuad }
            NumberAnimation { target: passwordBox; property: "shakeOffset"; to:   0; duration: 46; easing.type: Easing.OutQuad }
        }

        // Subtle border pulse while authenticating
        SequentialAnimation {
            id: checkPulseAnim
            running: root.isChecking
            loops: Animation.Infinite
            onRunningChanged: {
                if (!running)
                    passwordBox.pulseAlpha = 1.0;
            }
            NumberAnimation { target: passwordBox; property: "pulseAlpha"; to: 0.45; duration: 420; easing.type: Easing.InOutSine }
            NumberAnimation { target: passwordBox; property: "pulseAlpha"; to: 1.0;  duration: 420; easing.type: Easing.InOutSine }
        }

        Item {
            id: uiLayer
            anchors.fill: parent
            opacity: 0.0
            scale: 0.97
            transformOrigin: Item.Center

            // Clicking anywhere refocuses the password pill
            MouseArea {
                anchors.fill: parent
                onClicked: passwordInput.forceActiveFocus()
            }

            // =========================
            // TIME
            // =========================
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -180
                text: root.timeText
                color: root.colOnSurface
                font.family: "CodeNewRoman Nerd Font Mono"
                font.pixelSize: 96
                renderType: Text.NativeRendering
            }

            // =========================
            // DATE
            // =========================
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -80
                text: root.dateText
                color: root.colOnSurfaceVariant
                font.family: "Inter"
                font.pixelSize: 24
                renderType: Text.NativeRendering
            }

            // =========================
            // USER SELECTOR (minimal pills above password field)
            // =========================
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 44
                spacing: 10

                Repeater {
                    model: userModel
                    delegate: Rectangle {
                        readonly property bool selected: name === root.currentUser
                        height: 30
                        width: userLabel.implicitWidth + 24
                        radius: 15
                        color: selected ? root.colSurfaceInner : (userMouse.containsMouse ? root.colSurfaceSubtle : "transparent")
                        border.width: selected ? 1 : 0
                        border.color: root.colPrimaryOutline
                        scale: userMouse.pressed ? 0.96 : (userMouse.containsMouse ? 1.03 : 1.0)

                        Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                        Text {
                            id: userLabel
                            anchors.centerIn: parent
                            text: name
                            color: selected ? root.colOnSurface : root.colOnSurfaceVariant
                            opacity: selected ? 1.0 : (userMouse.containsMouse ? 0.9 : 0.65)
                            font.family: "Inter"
                            font.pixelSize: 14
                            font.weight: selected ? Font.Medium : Font.Normal
                            renderType: Text.NativeRendering

                            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            id: userMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.currentUser = name;
                                root.isFailed = false;
                                passwordInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // =========================
            // PASSWORD PILL
            // =========================
            Rectangle {
                id: passwordBox
                property real shakeOffset: 0
                property real pulseAlpha: 1.0

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: shakeOffset
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 104
                width: 300
                height: 54
                radius: 27
                color: root.colSurfaceInner
                scale: root.isChecking ? 0.985 : 1.0
                opacity: pulseAlpha
                border.width: 2
                border.color: root.isFailed
                    ? root.colError
                    : (root.isChecking
                        ? root.colSecondary
                        : (passwordInput.text.length > 0 ? root.colPrimary : root.colPrimaryOutline))

                Behavior on border.color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: "Password"
                    color: root.colOnSurfaceVariant
                    opacity: passwordInput.text.length === 0 ? 0.72 : 0.0
                    font.family: "Inter"
                    font.pixelSize: 16
                    renderType: Text.NativeRendering

                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }

                TextInput {
                    id: passwordInput
                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 22
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignHCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    color: root.colOnSurface
                    selectionColor: root.colPrimaryOutline
                    selectedTextColor: root.colOnSurface
                    font.family: "Inter"
                    font.pixelSize: 16
                    cursorVisible: false
                    focus: true
                    enabled: !root.isChecking && !root.isExiting
                    clip: true

                    onTextEdited: {
                        if (root.isFailed)
                            root.isFailed = false;
                    }

                    Keys.onReturnPressed: root.doLogin()
                    Keys.onEnterPressed: root.doLogin()
                    Keys.onEscapePressed: {
                        text = "";
                        root.isFailed = false;
                    }
                }
            }

            // Error feedback underneath password pill
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: passwordBox.bottom
                anchors.topMargin: 12
                text: "Wrong password"
                color: root.colError
                font.family: "Inter"
                font.pixelSize: 13
                opacity: root.isFailed ? 0.95 : 0.0
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                renderType: Text.NativeRendering
            }

            // Caps Lock warning pill
            Rectangle {
                readonly property bool capsActive: typeof keyboard !== "undefined" && keyboard.capsLock
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: passwordBox.bottom
                anchors.topMargin: root.isFailed ? 36 : 12
                height: 24
                width: sddmCapsLabel.implicitWidth + 20
                radius: 12
                color: root.colSurfaceInner
                border.width: 1
                border.color: root.colError
                opacity: capsActive ? 0.95 : 0.0
                visible: opacity > 0.01

                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                Text {
                    id: sddmCapsLabel
                    anchors.centerIn: parent
                    text: "󰪛  CAPS LOCK"
                    color: root.colError
                    font.family: "CodeNewRoman Nerd Font Mono"
                    font.pixelSize: 11
                    font.bold: true
                    renderType: Text.NativeRendering
                }
            }

            // =========================
            // BOTTOM-LEFT: POWER ACTIONS
            // =========================
            Row {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 28
                spacing: 10

                Repeater {
                    model: [
                        { glyph: "󰤄", action: "suspend", enabled: sddm.canSuspend },
                        { glyph: "󰜉", action: "reboot",  enabled: sddm.canReboot },
                        { glyph: "󰐥", action: "power",   enabled: sddm.canPowerOff }
                    ]

                    delegate: Rectangle {
                        visible: modelData.enabled
                        width: 40
                        height: 40
                        radius: 20
                        color: btnMouse.containsMouse ? root.colSurfaceHover : root.colSurfaceInner
                        border.width: 1
                        border.color: btnMouse.containsMouse ? root.colPrimaryOutline : root.colSubtleOutline
                        scale: btnMouse.pressed ? 0.92 : (btnMouse.containsMouse ? 1.06 : 1.0)

                        Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.glyph
                            color: btnMouse.containsMouse ? root.colPrimary : root.colOnSurface
                            font.family: "CodeNewRoman Nerd Font Mono"
                            font.pixelSize: 18
                            renderType: Text.NativeRendering

                            Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.doPowerAction(modelData.action)
                        }
                    }
                }
            }

            // =========================
            // BOTTOM-RIGHT: SESSION SWITCHER
            // =========================
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 28
                height: 36
                width: sessionLabel.implicitWidth + 28
                radius: 18
                color: sessMouse.containsMouse ? root.colSurfaceHover : root.colSurfaceInner
                border.width: 1
                border.color: sessMouse.containsMouse ? root.colPrimaryOutline : root.colSubtleOutline
                scale: sessMouse.pressed ? 0.96 : (sessMouse.containsMouse ? 1.03 : 1.0)

                Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                Text {
                    id: sessionLabel
                    anchors.centerIn: parent
                    text: root.currentSessionName !== "" ? root.currentSessionName : "Hyprland (uwsm-managed)"
                    color: sessMouse.containsMouse ? root.colOnSurface : root.colOnSurfaceVariant
                    font.family: "Inter"
                    font.pixelSize: 13
                    renderType: Text.NativeRendering

                    Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: sessMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cycleSession()
                }
            }
        }

        Connections {
            target: sddm
            function onLoginFailed() {
                root.isChecking = false;
                root.isExiting = false;
                root.isFailed = true;
                passwordInput.text = "";
                enterAnim.restart();
                shakeAnim.restart();
                passwordInput.forceActiveFocus();
            }
            function onLoginSucceeded() {
                root.isChecking = false;
                root.isFailed = false;
                if (!root.isExiting) {
                    root.isExiting = true;
                    exitAnim.start();
                }
            }
        }

        Component.onCompleted: {
            enterAnim.start();
            passwordInput.forceActiveFocus();
        }
    }
    EOF
  '';
in
{
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  security.pam.services.quickshell-lock = { };

  xdg.portal = {
    enable = true;

    extraPortals = with pkgs; [
      xdg-desktop-portal-hyprland
      xdg-desktop-portal-gtk
    ];

    config = {
      common.default = [ "gtk" ];
      hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      };
    };
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    QT_QPA_PLATFORM = "wayland;xcb";
    QT_SCALE_FACTOR_ROUNDING_POLICY = "PassThrough";
    LIBVA_DRIVER_NAME = "iHD";
    UWSM_SILENT_START = "2";
  };

  # Provide Polish XKB layout for SDDM (kwin_wayland --locale1) without enabling X11.
  services.xserver.xkb.layout = "pl";

  services.displayManager = {
    defaultSession = "hyprland-uwsm";

    sddm = {
      enable = true;
      wayland = {
        enable = true;
        compositor = "kwin";
      };
      autoNumlock = true;
      theme = "minimal";
      extraPackages = [
        sddmTheme
      ];
      settings = {
        General = {
          GreeterEnvironment = "QT_WAYLAND_SHELL_INTEGRATION=layer-shell,XCURSOR_THEME=${cursorTheme},XCURSOR_SIZE=${toString cursorSize},XCURSOR_PATH=/run/current-system/sw/share/icons";
        };
        Theme = {
          CursorTheme = cursorTheme;
          CursorSize = cursorSize;
        };
      };
    };
  };

  systemd.services.display-manager.environment = {
    XCURSOR_THEME = cursorTheme;
    XCURSOR_SIZE = toString cursorSize;
    XCURSOR_PATH = "/run/current-system/sw/share/icons";
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/sddm/.config 0755 sddm sddm -"
    "L+ /var/lib/sddm/.config/kcminputrc - - - - ${sddmKcmInputRc}"
  ];

  environment.systemPackages = [
    sddmTheme
    pkgs.catppuccin-cursors.mochaDark
  ];

  fonts.packages = [
    pkgs.inter
    pkgs.nerd-fonts.code-new-roman
    pkgs.nerd-fonts.jetbrains-mono
  ];
}
