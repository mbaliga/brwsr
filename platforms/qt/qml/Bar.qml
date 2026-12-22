import QtQuick 2.15

// The strip a question or a tool sits on: the page fades into the dark behind it, at the edge the
// orb is on.
Item {
    id: bar
    default property alias content: inner.data
    readonly property bool atBottom: shell.corner.indexOf("Bottom") === 0
    property double lift: 0
    anchors { left: parent.left; right: parent.right; bottom: atBottom ? parent.bottom : undefined; top: atBottom ? undefined : parent.top }
    height: inner.height + 84
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: bar.atBottom ? "transparent" : "#FA0A0809" }
            GradientStop { position: bar.atBottom ? 0.42 : 0.58; color: "#F20A0809" }
            GradientStop { position: 1; color: bar.atBottom ? "#FA0A0809" : "transparent" }
        }
    }
    MouseArea { anchors.fill: inner; onWheel: function(w) { w.accepted = true; } }
    Column {
        id: inner
        spacing: 8
        width: Math.min(parent.width - 48, 640)
        anchors.horizontalCenter: parent.horizontalCenter
        y: bar.atBottom ? bar.height - height - 22 - bar.lift : 22
    }
}
