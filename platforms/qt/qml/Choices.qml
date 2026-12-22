import QtQuick 2.15

// One of several, as words in a row; the chosen one is lit.
Flow {
    id: f
    property var options: []       // [{id, label}]
    property string current
    signal picked(string id)
    width: parent ? parent.width : 300
    spacing: 4
    Repeater {
        model: f.options
        Item {
            width: w.implicitWidth + 24; height: 40
            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.label
            Accessible.checked: modelData.id === f.current
            Accessible.onPressAction: f.picked(modelData.id)
            Rectangle { anchors.fill: parent; anchors.topMargin: 3; anchors.bottomMargin: 3; radius: height / 2; color: Ink.surfaceHigh; visible: modelData.id === f.current }
            Text { id: w; anchors.centerIn: parent; text: modelData.label; color: modelData.id === f.current ? Ink.text : Ink.dim; font.pixelSize: 14 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: f.picked(modelData.id) }
        }
    }
}
