import QtQuick 2.15

// Right click, or a long press: what can be done with the thing under the pointer.
Item {
    id: m
    objectName: "pageMenu"
    property var items: []            // [{text, run}]
    visible: items.length > 0
    function show(list, x, y) {
        items = list;
        card.x = Math.max(8, Math.min(m.width - card.width - 8, x));
        card.y = y + card.height + 8 > m.height ? Math.max(8, y - card.height) : y;
    }
    function hide() { items = []; }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: m.hide(); onWheel: function(w) { w.accepted = true; m.hide(); } }
    Rectangle {
        id: card
        width: 232; height: col.height + 16; radius: 18
        color: "#F516161A"
        Column {
            id: col
            y: 8; width: parent.width
            Repeater {
                model: m.items
                Item {
                    width: col.width; height: 38
                    Rectangle { anchors { fill: parent; leftMargin: 6; rightMargin: 6 } radius: 12; color: "white"; opacity: over.containsMouse ? 0.08 : 0 }
                    Text { anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter } text: modelData.text; color: Ink.text; font.pixelSize: 14; elide: Text.ElideRight }
                    Accessible.role: Accessible.MenuItem
                    Accessible.name: modelData.text
                    MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; onClicked: { var f = modelData.run; m.hide(); f(); } }
                }
            }
        }
    }
}
