import QtQuick 2.15

// The only thing brwsr puts on a page. Tap: address and menu. Pull: left back, right forward, down
// reload, up share. Hold, then drag: another corner. The distances are the Android app's own.
Item {
    id: orb
    objectName: "orb"
    property url icon
    property string letter
    property int progress: 100
    property bool plain: false
    property bool onPage: false
    property bool canGoBack: false
    property bool canGoForward: false
    signal tapped()
    signal pulled(string action)

    readonly property bool atRight: shell.corner.indexOf("Right") > 0
    readonly property bool atBottom: shell.corner.indexOf("Bottom") === 0
    readonly property double homeX: atRight ? parent.width - width - shell.inset : shell.inset
    readonly property double homeY: atBottom ? parent.height - height - shell.inset : shell.inset
    property double dx: 0
    property double dy: 0
    property string pull                // direction being pulled
    property bool armed: false
    property bool lifted: false
    readonly property string glyph: armed ? shell.actionOf(pull, canGoBack) : ""
    readonly property var names: ({ Back: qsTr("back"), Forward: qsTr("forward"), Reload: qsTr("reload"), Share: shell.hub ? qsTr("share") : qsTr("copy"), Wall: qsTr("pages") })

    width: 54; height: 54
    x: homeX + dx; y: homeY + dy

    ParallelAnimation {
        id: settle
        NumberAnimation { target: orb; property: "dx"; to: 0; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        NumberAnimation { target: orb; property: "dy"; to: 0; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
    }

    // The four pulls, faint while a finger is down; the live one brightens.
    Repeater {
        model: ["Left", "Right", "Down", "Up"]
        Glyph {
            readonly property bool can: shell.pullEnabled(modelData, orb.onPage, orb.canGoForward)
            readonly property int ux: modelData === "Left" ? -1 : modelData === "Right" ? 1 : 0
            readonly property int uy: modelData === "Up" ? -1 : modelData === "Down" ? 1 : 0
            name: modelData === "Left" ? "Up" : modelData === "Right" ? "Up" : modelData
            rotation: modelData === "Left" ? -90 : modelData === "Right" ? 90 : 0
            width: 16; height: 16
            x: 19 + ux * 53; y: 19 + uy * 53
            color: orb.pull === modelData && can ? Ink.bright : "white"
            opacity: !area.pressed || orb.lifted || orb.armed || !orb.onPage ? 0 : orb.pull === modelData && can ? 1 : can ? 0.4 : 0.12
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
    }

    Rectangle { anchors.centerIn: parent; anchors.verticalCenterOffset: 3; width: 60; height: 60; radius: 30; color: "black"; opacity: 0.22 }
    Rectangle {
        id: face
        anchors.fill: parent; radius: 27
        scale: orb.lifted ? 1.14 : 1
        Behavior on scale { NumberAnimation { duration: 140 } }
        gradient: Gradient { GradientStop { position: 0; color: Ink.surfaceHigh } GradientStop { position: 1; color: Ink.surface } }
        border.width: 1
        border.color: orb.plain ? Ink.warning : Ink.rim

        Rectangle {
            anchors.centerIn: parent
            width: 34; height: 34; radius: 17
            color: orb.armed ? Ink.bright : orb.onPage ? "#E9E6E2" : "transparent"
            Behavior on color { ColorAnimation { duration: 90 } }
            Glyph { anchors.centerIn: parent; visible: orb.armed; name: orb.glyph; color: Ink.near }
            Glyph { anchors.centerIn: parent; visible: !orb.armed && !orb.onPage; name: "Search"; color: Ink.text; width: 22; height: 22 }
            Image {
                id: pic
                anchors.centerIn: parent; width: 20; height: 20; sourceSize: Qt.size(40, 40)
                visible: !orb.armed && orb.onPage && status === Image.Ready
                source: orb.icon; fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
            }
            Text { anchors.centerIn: parent; visible: !orb.armed && orb.onPage && !pic.visible; text: orb.letter; color: Ink.near; font.pixelSize: 15 }
        }

        // The ring fills while the page loads.
        Canvas {
            id: ring
            anchors.fill: parent
            property double shown: orb.progress
            visible: orb.onPage && orb.progress > 0 && orb.progress < 100
            Behavior on shown { enabled: ring.visible; NumberAnimation { duration: 180 } }
            onShownChanged: requestPaint()
            onVisibleChanged: requestPaint()
            onPaint: {
                var c = getContext("2d");
                c.reset();
                c.strokeStyle = Ink.accent; c.lineWidth = 2.5; c.lineCap = "round";
                c.beginPath(); c.arc(width / 2, height / 2, width / 2 - 1.4, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * shown / 100, false); c.stroke();
            }
        }
    }
    Text {
        visible: orb.armed
        text: (orb.names[orb.glyph] || "").toUpperCase()
        color: Ink.bright; font.pixelSize: 10; font.family: Ink.mono; font.letterSpacing: 1; style: Text.Outline; styleColor: Ink.near
        x: 27 - width / 2 + (orb.pull === "Left" ? -(width / 2 + 40) : orb.pull === "Right" ? (orb.atRight ? 0 : width / 2 + 40) : 0)
        y: orb.pull === "Up" || (orb.pull === "Right" && orb.atRight) || (orb.pull === "Down" && orb.atBottom) ? -24 : orb.pull === "Down" ? 66 : 20
    }

    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Address and menu")
    Accessible.onPressAction: orb.tapped()

    MouseArea {
        id: area
        anchors.fill: parent; anchors.margins: -5
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        pressAndHoldInterval: 450
        property point from
        property bool moved: false
        function away(mouse) { var p = mapToItem(orb.parent, mouse.x, mouse.y); return Qt.point(p.x - from.x, p.y - from.y); }

        onPressed: function(mouse) { settle.stop(); from = mapToItem(orb.parent, mouse.x, mouse.y); moved = false; }
        onPressAndHold: if (!moved) orb.lifted = true
        onPositionChanged: function(mouse) {
            var d = away(mouse);
            if (orb.lifted) { orb.dx = d.x; orb.dy = d.y; return; }
            if (!moved && Math.sqrt(d.x * d.x + d.y * d.y) < 10) return;
            moved = true;
            var way = shell.pullOf(d.x, d.y), far = Math.max(Math.abs(d.x), Math.abs(d.y));
            var can = shell.pullEnabled(way, orb.onPage, orb.canGoForward), off = shell.pullOffset(far, can);
            orb.pull = way;
            orb.dx = way === "Left" ? -off : way === "Right" ? off : 0;
            orb.dy = way === "Up" ? -off : way === "Down" ? off : 0;
            orb.armed = can && far >= shell.armAt(way);
        }
        onReleased: {
            if (orb.lifted) {
                var cx = orb.x + 27, cy = orb.y + 27, atX = orb.x, atY = orb.y;
                orb.lifted = false;
                shell.corner = shell.nearestCorner(cx, cy, orb.parent.width, orb.parent.height);
                orb.dx = atX - orb.homeX; orb.dy = atY - orb.homeY;
            } else if (!moved) orb.tapped();
            else if (orb.armed) { var act = orb.glyph; orb.done(); orb.pulled(act); return; }
            orb.done();
        }
        onCanceled: { orb.lifted = false; orb.done(); }
    }
    function done() { armed = false; pull = ""; settle.restart(); }
}
