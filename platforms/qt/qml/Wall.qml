import QtQuick 2.15

// Where brwsr opens, and what it has instead of tabs: every open page, edge to edge, each with its
// address on a gradient at its foot. Pinch, or ctrl and the wheel, for more or fewer to a row.
Item {
    id: wall
    objectName: "wall"
    property var browser
    property ListModel model           // {pid} for open pages, {site…} rows when there are none
    property int chosen: -1            // for the arrow keys
    readonly property int cols: Math.max(1, shell.cols)
    readonly property double tileW: width / cols
    readonly property double tileH: tileW / shell.tileAspect(width, height)
    signal opened(int index, rect from)
    signal closed(int index)
    signal typed(string text)

    function rectOf(i) { return Qt.rect((i % cols) * tileW, Math.floor(i / cols) * tileH - view.contentY, tileW, tileH); }
    function reveal(i) {
        if (i < 0) return;
        var top = Math.floor(i / cols) * tileH, max = Math.max(0, view.contentHeight - view.height);
        view.contentY = Math.max(0, Math.min(max, top - Math.max(0, view.height - tileH) / 2));
    }

    Rectangle { anchors.fill: parent; color: Ink.near }

    Flickable {
        id: view
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.ceil(wall.model.count / wall.cols) * wall.tileH
        boundsBehavior: Flickable.DragOverBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: !pinch.active

        Repeater {
            model: wall.model
            Item {
                id: tile
                objectName: "tile"
                readonly property var page: model.pid > 0 ? wall.browser.pageOf(model.pid) : null
                readonly property string host: page ? page.host : model.host
                readonly property string address: page ? shell.pretty(page.url) : model.host
                readonly property string name: page && page.title ? page.title : model.title || shell.displayName(host)
                readonly property url shot: page && page.picture.toString() ? page.picture : saved
                property url saved
                readonly property double hue: { var h = 0; for (var i = 0; i < host.length; i++) h = (h * 31 + host.charCodeAt(i)) % 360; return h / 360; }
                readonly property bool near: y + height > view.contentY - view.height && y < view.contentY + view.height * 2
                function look() { var p = shell.picture(host, "page", true); saved = p ? shell.fileUrl(p) : ""; }
                Component.onCompleted: { look(); ready = true; }
                onHostChanged: look()

                property bool ready: false
                x: (index % wall.cols) * wall.tileW
                y: Math.floor(index / wall.cols) * wall.tileH
                width: wall.tileW + 0.5; height: wall.tileH + 0.5
                clip: true
                Behavior on x { enabled: tile.ready && reflow.running; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: tile.ready && reflow.running; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: tile.ready && reflow.running; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: tile.ready && reflow.running; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                // Nothing to show yet: a colour of the site's own and its first letter.
                Rectangle {
                    anchors.fill: parent
                    visible: face.status !== Image.Ready
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.hsva(tile.hue, 0.38, 0.34, 1) }
                        GradientStop { position: 1; color: Qt.hsva(tile.hue, 0.5, 0.13, 1) }
                    }
                    Text {
                        anchors.centerIn: parent; anchors.verticalCenterOffset: -6
                        text: (tile.name || tile.host).charAt(0).toUpperCase()
                        color: "#E0FFFFFF"; font.pixelSize: Math.max(18, Math.min(76, tile.width * 0.24)); font.weight: Font.Light
                    }
                }
                Image {
                    id: face
                    // As wide as the tile and cut at its foot: the top of the page is what you know it by.
                    width: parent.width
                    height: implicitWidth > 0 ? Math.max(parent.height, width * implicitHeight / implicitWidth) : parent.height
                    fillMode: Image.PreserveAspectCrop
                    source: tile.near ? tile.shot : ""
                    asynchronous: !(tile.page && tile.page.picture.toString())
                    cache: false; smooth: true; mipmap: true
                }
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: Math.min(parent.height, foot.height + (wall.cols >= 5 ? 22 : 44))
                    gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.55; color: "#8C000000" } GradientStop { position: 1; color: "#E6000000" } }
                }
                Text {
                    id: foot
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: wall.cols >= 5 ? 6 : 12 }
                    text: tile.address; color: Ink.text; elide: Text.ElideRight
                    font.pixelSize: wall.cols >= 5 ? 10 : 12; font.family: Ink.mono; font.weight: Font.Medium
                }
                Rectangle { anchors.fill: parent; color: "white"; opacity: press.pressed ? 0.1 : press.containsMouse && !shut.containsMouse ? 0.05 : 0; Behavior on opacity { NumberAnimation { duration: 100 } } }
                Rectangle { anchors.fill: parent; color: "transparent"; border.width: 2; border.color: Ink.accent; visible: wall.chosen === index }

                Accessible.role: Accessible.Button
                Accessible.name: tile.name + ", " + tile.address
                Accessible.onPressAction: wall.opened(index, wall.rectOf(index))

                MouseArea {
                    id: press
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: function(m) {
                        if (m.button === Qt.MiddleButton) { if (tile.page) wall.closed(index); }
                        else if (m.button === Qt.RightButton) { if (!tile.page) held(); }
                        else wall.opened(index, wall.rectOf(index));
                    }
                    onPressAndHold: if (!tile.page) held()
                    function held() { wall.browser.siteActions(tile.host, model.url, tile.name); }
                }
                // × closes an open page. Always there for a finger, on hover for a mouse.
                Item {
                    visible: tile.page !== null && (shell.hub || press.containsMouse || shut.containsMouse || wall.chosen === index)
                    anchors { top: parent.top; right: parent.right }
                    width: 40; height: 40
                    Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: shut.containsMouse ? Ink.edge : "#CC16161A" }
                    Glyph { anchors.centerIn: parent; name: "Close"; width: 12; height: 12; color: Ink.text }
                    MouseArea { id: shut; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wall.closed(index); Accessible.role: Accessible.Button; Accessible.name: qsTr("Close %1").arg(tile.name) }
                }
            }
        }
    }

    // Ctrl and the wheel, over everything; a plain wheel falls through to the scrolling below.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: function(w) {
            if (w.modifiers & Qt.ControlModifier) { wall.density(function() { shell.wheelCols(w.angleDelta.y); }); w.accepted = true; }
            else w.accepted = false;
        }
    }
    PinchHandler {
        id: pinch
        target: null
        property int startCols: 3
        onActiveChanged: if (active) startCols = shell.cols
        onActiveScaleChanged: if (active) wall.density(function() { shell.cols = shell.colsFor(pinch.startCols, pinch.activeScale); })
    }

    /** Runs [change] and lets the tiles glide to their new places, keeping the same page in view. */
    function density(change) {
        var was = cols, mid = Math.floor((view.contentY + view.height / 2) / tileH) * cols;
        reflow.restart();
        change();
        if (cols === was) return;
        var max = Math.max(0, Math.ceil(model.count / cols) * tileH - view.height);
        slide.to = Math.max(0, Math.min(max, Math.floor(mid / cols) * tileH + tileH / 2 - view.height / 2));
        slide.restart();
    }
    Timer { id: reflow; interval: 320 }
    NumberAnimation { id: slide; target: view; property: "contentY"; duration: 260; easing.type: Easing.OutCubic }

    Keys.onPressed: function(e) {
        var n = model.count, step = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -cols, [Qt.Key_Down]: cols }[e.key];
        if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
        if (step !== undefined) {
            chosen = chosen < 0 ? 0 : Math.max(0, Math.min(n - 1, chosen + step));
            reveal(chosen); e.accepted = true;
        } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && chosen >= 0 && chosen < n) { opened(chosen, rectOf(chosen)); e.accepted = true; }
        else if (e.key === Qt.Key_Delete && chosen >= 0 && chosen < n && model.get(chosen).pid > 0) { closed(chosen); e.accepted = true; }
        else if (e.key === Qt.Key_Escape) { chosen = -1; e.accepted = true; }
        // Just start typing.
        else if (e.text.length === 1 && e.text.charCodeAt(0) > 32) { typed(e.text); e.accepted = true; }
    }
}
