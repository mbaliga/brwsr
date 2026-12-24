import QtQuick 2.15

Bar {
    id: f
    objectName: "findBar"
    property var page
    property int found: -1
    signal done()
    function look(back) {
        if (!page || !page.view) return;
        // 1 is "backward" in both versions of the engine.
        page.view.findText(words.text, back ? 1 : 0, function(r) { f.found = words.text === "" ? -1 : typeof r === "object" ? r.numberOfMatches : r ? 1 : 0; });
    }
    Component.onCompleted: words.forceActiveFocus()
    Component.onDestruction: if (page && page.view) page.view.findText("")
    Rectangle {
        width: parent.width; height: 46; radius: 23; color: Ink.groove
        TextInput {
            id: words
            anchors { fill: parent; leftMargin: 18; rightMargin: 60 } verticalAlignment: TextInput.AlignVCenter; color: Ink.text; font.pixelSize: 15; clip: true; selectByMouse: true
            onTextChanged: f.look(false)
            Keys.onReturnPressed: function(e) { f.look(e.modifiers & Qt.ShiftModifier); }
            Keys.onEscapePressed: f.done()
            Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: parent.text === ""; text: qsTr("Find on page"); color: Ink.faint; font.pixelSize: 15 }
        }
        Text { anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } text: f.found < 0 ? "" : f.found; color: f.found === 0 ? Ink.warning : Ink.dim; font.pixelSize: 13; font.family: Ink.mono }
    }
    Row {
        spacing: 4
        Chip { text: qsTr("Next"); onTapped: f.look(false) }
        Chip { text: qsTr("Previous"); onTapped: f.look(true) }
        Chip { text: qsTr("Done"); onTapped: f.done() }
    }
}
