import QtQuick 2.15

Rectangle {
    id: b
    property string glyph
    property string label
    property bool filled: false
    property color tint: filled ? Ink.near : Ink.text
    signal tapped()
    width: 54; height: width; radius: width / 2
    color: filled ? (area.pressed ? Ink.accent : Ink.bright) : area.pressed ? Ink.surfaceHigh : Ink.surface
    border.width: filled ? 0 : 1
    border.color: Ink.rim
    opacity: enabled ? 1 : 0.35
    Glyph { anchors.centerIn: parent; name: b.glyph; color: b.tint; width: Math.min(20, b.width * 0.46); height: width }
    Accessible.role: Accessible.Button
    Accessible.name: b.label
    Accessible.onPressAction: b.tapped()
    MouseArea { id: area; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: b.tapped() }
}
