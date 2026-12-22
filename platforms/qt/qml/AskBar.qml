import QtQuick 2.15

// A yes-or-no: save this file, open that program. One at a time, and nothing happens until yes.
Bar {
    id: a
    objectName: "askBar"
    property string title
    property string note
    property string yes
    property string no: qsTr("No")
    signal answered(bool ok)
    Text { width: parent.width; text: a.title; color: Ink.text; font.pixelSize: 17; elide: Text.ElideMiddle }
    Text { width: parent.width; visible: a.note !== ""; text: a.note; color: Ink.dim; font.pixelSize: 13; elide: Text.ElideRight }
    Row {
        spacing: 4
        Chip { objectName: "askYes"; text: a.yes; accent: true; onTapped: a.answered(true) }
        Chip { objectName: "askNo"; visible: a.no !== ""; text: a.no; onTapped: a.answered(false) }
    }
}
