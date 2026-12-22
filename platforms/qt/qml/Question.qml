import QtQuick 2.15

// A question from the page itself: an alert, a yes-or-no, a line to fill in, or a name and password
// the site's server wants. It always says which site is asking.
FocusScope {
    id: q
    objectName: "question"
    property var request: null
    property bool signIn: false
    property string from
    readonly property bool asks: request !== null && !signIn && request.type === 2
    readonly property bool choice: signIn || (request !== null && request.type !== 0)
    visible: request !== null

    function show(r, isSignIn, host) {
        // A second question while one is up is answered "no" rather than piled on top.
        if (request) { r.dialogReject(); return; }
        signIn = isSignIn; from = host; request = r;
        line.text = isSignIn ? "" : r.defaultText || ""; secret.text = "";
        q.forceActiveFocus();
        if (isSignIn || r.type === 2) line.forceActiveFocus();
    }
    function answer(ok) {
        var r = request;
        if (!r) return;
        request = null;
        if (!ok) r.dialogReject();
        else if (signIn) r.dialogAccept(line.text, secret.text);
        else if (r.type === 2) r.dialogAccept(line.text);
        else r.dialogAccept();
        secret.text = "";
    }
    Keys.onEscapePressed: answer(false)
    Keys.onReturnPressed: answer(true)

    Rectangle { anchors.fill: parent; color: "#C40A0809" }
    MouseArea { anchors.fill: parent; onWheel: function(w) { w.accepted = true; } }
    Column {
        anchors.centerIn: parent
        width: Math.min(parent.width - 64, 440)
        spacing: 16
        Text { width: parent.width; text: q.signIn ? qsTr("%1 wants a name and password").arg(q.from) : q.request && q.request.type === 3 ? qsTr("Leave this page?") : qsTr("%1 says").arg(q.from); color: Ink.dim; font.pixelSize: 13; font.family: Ink.mono; elide: Text.ElideMiddle }
        Text { width: parent.width; visible: text !== ""; text: q.request ? (q.signIn ? (q.request.realm || "") : q.request.type === 3 ? qsTr("What you've typed may be lost.") : q.request.message) : ""; textFormat: Text.PlainText; color: Ink.text; font.pixelSize: 17; lineHeight: 1.3; wrapMode: Text.Wrap; maximumLineCount: 14; elide: Text.ElideRight }
        Rectangle { visible: q.asks || q.signIn; width: parent.width; height: 46; radius: 23; color: Ink.groove; TextInput { id: line; anchors { fill: parent; leftMargin: 18; rightMargin: 18 } verticalAlignment: TextInput.AlignVCenter; color: Ink.text; font.pixelSize: 16; clip: true; selectByMouse: true; onAccepted: if (q.signIn) secret.forceActiveFocus(); else q.answer(true) } }
        Rectangle { visible: q.signIn; width: parent.width; height: 46; radius: 23; color: Ink.groove; TextInput { id: secret; anchors { fill: parent; leftMargin: 18; rightMargin: 18 } verticalAlignment: TextInput.AlignVCenter; echoMode: TextInput.Password; color: Ink.text; font.pixelSize: 16; clip: true; onAccepted: q.answer(true) } }
        Row {
            spacing: 4; topPadding: 6
            Chip { objectName: "questionYes"; text: q.signIn ? qsTr("Sign in") : q.request && q.request.type === 3 ? qsTr("Leave") : qsTr("OK"); accent: true; onTapped: q.answer(true) }
            Chip { visible: q.choice; text: q.request && q.request.type === 3 ? qsTr("Stay") : qsTr("Cancel"); onTapped: q.answer(false) }
        }
    }
}
