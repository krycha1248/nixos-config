import QtQuick

// Tracks real pointer movement over a modal card so keyboard navigation and
// ListView/GridView scrolling never fight with a stationary mouse cursor.
HoverHandler {
    id: guard

    // Function (rootX, rootY) => int index under pointer in card coordinates, or -1
    required property var indexAtPoint

    property real lastMouseX: -1
    property real lastMouseY: -1
    property int parkedIndex: -1
    property bool keyboardMode: true

    signal hoveredIndex(int index)

    function lockKeyboard() {
        keyboardMode = true
        parkedIndex = (lastMouseX >= 0 && lastMouseY >= 0)
            ? indexAtPoint(lastMouseX, lastMouseY)
            : -1
    }

    function updateParked() {
        if (keyboardMode && lastMouseX >= 0 && lastMouseY >= 0)
            parkedIndex = indexAtPoint(lastMouseX, lastMouseY)
    }

    Timer {
        id: settleTimer
        interval: 80
        running: true
    }

    onPointChanged: {
        const p = point.position
        if (lastMouseX < 0) {
            lastMouseX = p.x
            lastMouseY = p.y
            if (settleTimer.running) {
                parkedIndex = indexAtPoint(p.x, p.y)
                return
            }
        } else {
            if (Math.abs(p.x - lastMouseX) < 2 && Math.abs(p.y - lastMouseY) < 2)
                return
            lastMouseX = p.x
            lastMouseY = p.y
        }
        const idx = indexAtPoint(p.x, p.y)
        if (idx < 0)
            return
        if (keyboardMode) {
            if (idx === parkedIndex)
                return
            keyboardMode = false
        }
        hoveredIndex(idx)
    }
}
