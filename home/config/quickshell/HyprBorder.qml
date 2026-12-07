import QtQuick
import QtQuick.Shapes

Shape {
    id: root

    required property var shell
    property real radius: 14
    property real borderWidth: 2
    property bool solid: false
    property color solidColor: shell.colPrimary

    anchors.fill: parent
    z: 100
    preferredRendererType: Shape.CurveRenderer
    antialiasing: true

    ShapePath {
        fillColor: "transparent"
        strokeWidth: root.borderWidth

        strokeGradient: LinearGradient {
            // Matches Hyprland `general.col.active_border`: primary (#ee) -> tertiary (#ee) @ 45deg
            x1: 0
            y1: root.height
            x2: root.width
            y2: 0

            GradientStop {
                position: 0.0
                color: root.solid
                    ? root.solidColor
                    : Qt.rgba(root.shell.colPrimary.r, root.shell.colPrimary.g, root.shell.colPrimary.b, 0.933)
            }
            GradientStop {
                position: 1.0
                color: root.solid
                    ? root.solidColor
                    : Qt.rgba(root.shell.colTertiary.r, root.shell.colTertiary.g, root.shell.colTertiary.b, 0.933)
            }
        }

        PathRectangle {
            x: root.borderWidth / 2
            y: root.borderWidth / 2
            width: Math.max(0, root.width - root.borderWidth)
            height: Math.max(0, root.height - root.borderWidth)
            radius: Math.max(0, root.radius - root.borderWidth / 2)
        }
    }
}
