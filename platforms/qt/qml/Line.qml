import QtQuick 2.15

// One line of a menu: words, a quieter note, and at most a switch. No boxes, no rules between them.
Item {
    id: l
    property string text
    property string note
    property bool toggle: false
    property bool on: false
    property bool more: false
    property color color: Ink.text
    signal tapped()
    width: parent ? parent.width : 300
    height: Math.max(48, words.height + 16)
    activeFocusOnTab: true
    Accessible.role: toggle ? Accessible.CheckBox : Accessible.Button
    Accessible.name: note ? text + ", " + note : text
    Accessible.checked: on
    Accessible.onPressAction: l.tapped()
    Keys.onReturnPressed: l.tapped()
    Keys.onSpacePressed: l.tapped()

    Rectangle { anchors.fill: parent; anchors.leftMargin: -14; anchors.rightMargin: -14; radius: 16; color: "white"; opacity: area.pressed ? 0.09 : area.containsMouse || l.activeFocus ? 0.05 : 0 }
    Column {
        id: words
        anchors { left: parent.left; right: parent.right; rightMargin: l.toggle ? 60 : l.more ? 28 : 0; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text { width: parent.width; text: l.text; color: l.color; font.pixelSize: 16; elide: Text.ElideRight }
        Text { width: parent.width; visible: l.note !== ""; text: l.note; color: Ink.dim; font.pixelSize: 12; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
    }
    Rectangle {
        visible: l.toggle
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 44; height: 26; radius: 13
        color: l.on ? Ink.accent : Ink.surfaceHigh
        Behavior on color { ColorAnimation { duration: 140 } }
        Rectangle {
            width: 18; height: 18; radius: 9; y: 4
            x: l.on ? 22 : 4
            color: l.on ? Ink.near : Ink.dim
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
    }
    Text { visible: l.more; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "›"; color: Ink.dim; font.pixelSize: 20 }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: l.tapped() }
}
