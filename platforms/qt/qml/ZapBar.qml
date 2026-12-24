import QtQuick 2.15

// The controls for zapping. The page does the pointing (zappr.js); this says what to do with it.
Bar {
    id: z
    objectName: "zapBar"
    property var page
    property bool searching: false
    property int count: -1
    property string kind
    property int up: 0
    readonly property var sel: page ? page.zapped : null
    signal done()

    function call(f, then) { page.run("window.__brwsrZappr&&__brwsrZappr." + f, then); }
    function search() {
        call("search(" + shell.quote(query.text) + "," + up + ")", function(r) { var o = {}; try { o = JSON.parse(r); } catch (e) {} z.count = o.count === undefined ? -1 : o.count; z.kind = o.mode || ""; });
    }
    function zap(alike) { call("zap(" + alike + ")", function(s) { if (s) shell.zap(z.page.host, s); z.page.zapped = null; }); }
    function zapFound() {
        call("zapSearch()", function(r) {
            var o = null; try { o = JSON.parse(r); } catch (e) {}
            if (!o) return;
            if (o.type === "css") shell.zap(z.page.host, o.selector); else if (o.type === "text") shell.zapText(z.page.host, o.text, o.up);
            z.count = -1; query.clear();
        });
    }

    Text {
        visible: !z.searching
        width: parent.width; elide: Text.ElideRight
        text: z.sel ? z.sel.desc : shell.hub ? qsTr("Tap anything on the page") : qsTr("Click anything on the page")
        color: z.sel ? Ink.text : Ink.dim; font.pixelSize: 14; font.family: z.sel ? Ink.mono : Qt.application.font.family
    }
    Rectangle {
        visible: z.searching
        width: parent.width; height: 46; radius: 23; color: Ink.groove
        TextInput {
            id: query
            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
            verticalAlignment: TextInput.AlignVCenter; color: Ink.text; font.pixelSize: 15; font.family: Ink.mono; clip: true; selectByMouse: true
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            onTextChanged: soon.restart()
            Keys.onEscapePressed: z.done()
            Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: parent.text === ""; text: qsTr(".selector, or words on the page"); color: Ink.faint; font.pixelSize: 15 }
        }
        Timer { id: soon; interval: 250; onTriggered: if (z.searching) z.search() }
    }
    Flow {
        width: parent.width; spacing: 4
        visible: !z.searching
        Chip { objectName: "zapIt"; text: qsTr("Zap"); accent: true; enabled: z.sel !== null; onTapped: z.zap(false) }
        Chip { visible: z.sel !== null && z.sel.similarCount > 1; text: qsTr("All %1 alike").arg(z.sel ? z.sel.similarCount : 0); onTapped: z.zap(true) }
        Chip { text: qsTr("Wider"); enabled: z.sel !== null; onTapped: z.call("parent()") }
        Chip { text: qsTr("Narrower"); enabled: z.sel !== null; onTapped: z.call("child()") }
        Chip { text: qsTr("Search"); onTapped: { z.searching = true; query.forceActiveFocus(); } }
        Chip { objectName: "zapDone"; text: qsTr("Done"); onTapped: z.done() }
    }
    Flow {
        width: parent.width; spacing: 4
        visible: z.searching
        Chip { text: z.count > 0 ? qsTr("Zap all %1").arg(z.count) : qsTr("Zap all"); accent: true; enabled: z.count > 0; onTapped: z.zapFound() }
        Chip { visible: z.kind === "text"; text: qsTr("Wider"); onTapped: { z.up++; z.search(); } }
        Chip { visible: z.kind === "text" && z.up > 0; text: qsTr("Narrower"); onTapped: { z.up--; z.search(); } }
        Chip { text: qsTr("Point instead"); onTapped: { z.searching = false; query.clear(); z.call("search('',0)"); } }
        Chip { text: qsTr("Done"); onTapped: z.done() }
    }
}
