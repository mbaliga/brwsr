import QtQuick 2.15

// The top of a sheet: what it is about, and the way back.
Item {
    id: h
    property string text
    signal back()
    width: parent ? parent.width : 300; height: 64
    RoundButton { id: b; glyph: "Back"; label: qsTr("Back"); width: 40; x: -10; anchors.verticalCenter: parent.verticalCenter; color: "transparent"; border.width: 0; onTapped: h.back() }
    Text { anchors { left: b.right; leftMargin: 8; right: parent.right; verticalCenter: parent.verticalCenter } text: h.text; color: Ink.text; font.pixelSize: 20; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
}
