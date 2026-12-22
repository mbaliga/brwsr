import QtQuick 2.15

// A choice in words. Only the one that matters is filled; the others are just their words.
Rectangle {
    id: c
    property string text
    property bool accent: false
    signal tapped()
    height: 40; radius: 20
    width: t.implicitWidth + (accent ? 36 : 20)
    color: accent && enabled ? (area.pressed ? Ink.bright : Ink.accent) : area.pressed ? Ink.surfaceHigh : "transparent"
    Text {
        id: t
        anchors.centerIn: parent
        text: c.text
        color: !c.enabled ? Ink.faint : c.accent ? Ink.near : Ink.text
        font.pixelSize: 14; font.weight: Font.Medium
    }
    Accessible.role: Accessible.Button
    Accessible.name: c.text
    Accessible.onPressAction: c.tapped()
    MouseArea { id: area; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: c.tapped() }
}
