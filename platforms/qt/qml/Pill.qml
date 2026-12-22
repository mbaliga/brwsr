import QtQuick 2.15

// The orb, opened: the address, what it could mean, and the menu. It rises from the orb's own edge
// out of the dark, with no box around it.
FocusScope {
    id: pill
    objectName: "pill"
    property var browser
    property var page: null            // the page underneath; null on the wall
    property string mode               // "", "address", "menu", "site", "settings"
    property string start              // text to open with
    property var asked: []             // the search engine's own suggestions
    property int chosen: -1
    readonly property bool atBottom: shell.corner.indexOf("Bottom") === 0
    readonly property bool atRight: shell.corner.indexOf("Right") > 0
    readonly property var list: {
        if (mode !== "address" || !edited) return [];
        var q = field.text, out = shell.find(q, browser.openList());
        for (var i = 0; i < asked.length && out.length < 9; i++) out.push({ url: "", title: asked[i], words: asked[i] });
        return out;
    }
    property bool edited: false
    signal go(string text)
    signal pick(string url, bool open)
    signal closed()

    visible: opacity > 0
    opacity: mode ? 1 : 0
    enabled: mode !== ""
    Behavior on opacity { NumberAnimation { duration: 160 } }

    function show(what, text) {
        start = text === undefined ? (page && page.url ? shell.pretty(page.url) : "") : text;
        asked = []; chosen = -1;
        edited = text !== undefined && text !== "";
        mode = what;
        field.text = start;
        if (what === "address") { field.forceActiveFocus(); if (edited) field.cursorPosition = field.text.length; else field.selectAll(); Qt.inputMethod.show(); if (edited) shell.ask(field.text); }
        else { pill.forceActiveFocus(); Qt.inputMethod.hide(); }
    }
    function hide() { if (!mode) return; mode = ""; shell.ask(""); Qt.inputMethod.hide(); closed(); }

    Connections { target: shell; function onSuggested(typed, words) { if (typed === field.text) pill.asked = words; } }

    Keys.onEscapePressed: if (mode === "site" || mode === "settings") mode = "menu"; else hide()

    Rectangle {
        anchors.fill: parent
        // Dark where there are words to read; the page shows only at the far edge, and not behind a menu.
        readonly property color far: pill.mode === "address" || pill.mode === "" ? "#8C060506" : "#F2060506"
        Behavior on far { ColorAnimation { duration: 160 } }
        id: dark
        gradient: Gradient {
            GradientStop { position: 0; color: pill.atBottom ? dark.far : "#FC060506" }
            GradientStop { position: pill.atBottom ? 0.34 : 0.66; color: "#F2060506" }
            GradientStop { position: 1; color: pill.atBottom ? "#FC060506" : dark.far }
        }
        MouseArea { anchors.fill: parent; onClicked: pill.hide(); onWheel: function(w) { w.accepted = true; } }
    }

    readonly property double bar: 54
    readonly property double barWidth: Math.min(width - 32, 760)
    readonly property double barX: atRight ? width - barWidth - Math.min(shell.inset, Math.max(16, (width - barWidth) / 2)) : Math.min(shell.inset, Math.max(16, (width - barWidth) / 2))
    readonly property double barY: atBottom ? height - bar - Math.min(shell.inset, 40) : Math.min(shell.inset, 40)

    // The address.
    Row {
        id: row
        x: pill.barX; y: pill.barY; width: pill.barWidth; height: pill.bar
        spacing: 8
        layoutDirection: pill.atRight ? Qt.RightToLeft : Qt.LeftToRight
        visible: pill.mode === "address" || pill.mode === "menu"

        RoundButton { objectName: "go"; glyph: "Forward"; label: qsTr("Go"); filled: true; visible: pill.mode === "address"; onTapped: pill.go(field.text) }
        Rectangle {
            width: row.width - 62 * (pill.mode === "address" ? 2 : 1); height: pill.bar; radius: height / 2
            color: Ink.surface; border.width: 1; border.color: Ink.rim
            clip: true
            TextInput {
                id: field
                objectName: "address"
                anchors { fill: parent; leftMargin: 22; rightMargin: clear.visible ? 50 : 22 }
                verticalAlignment: TextInput.AlignVCenter
                color: Ink.text; selectionColor: Ink.accent; selectedTextColor: Ink.near
                font.pixelSize: 16; clip: true; selectByMouse: true
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhPreferLowercase
                onTextEdited: { pill.edited = true; pill.chosen = -1; pill.asked = []; shell.ask(text); }
                onActiveFocusChanged: if (activeFocus && pill.mode === "menu") pill.show("address")
                onAccepted: {
                    if (pill.chosen >= 0 && pill.chosen < pill.list.length) results.take(pill.list[pill.chosen]);
                    else pill.go(text);
                }
                Keys.onPressed: function(e) {
                    var n = pill.list.length, d = e.key === Qt.Key_Down ? 1 : e.key === Qt.Key_Up ? -1 : 0;
                    if (!d || !n) return;
                    // The list grows away from the bar, so "up" on screen is always toward older rows.
                    pill.chosen = Math.max(-1, Math.min(n - 1, pill.chosen + (pill.atBottom ? -d : d)));
                    e.accepted = true;
                }
                Accessible.role: Accessible.EditableText
                Accessible.name: qsTr("Search or address")
            }
            Text { anchors.fill: field; verticalAlignment: Text.AlignVCenter; visible: field.text === "" && !field.inputMethodComposing; text: qsTr("Search or address"); color: Ink.faint; font.pixelSize: 16 }
            RoundButton { id: clear; glyph: "Close"; label: qsTr("Clear"); width: 34; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } color: "transparent"; border.width: 0; tint: Ink.dim; visible: field.text !== "" && pill.mode === "address"; onTapped: { field.clear(); pill.edited = true; pill.asked = []; shell.ask(""); field.forceActiveFocus(); } }
        }
        RoundButton { objectName: "menuButton"; glyph: pill.mode === "menu" ? "Close" : "Dots"; label: pill.mode === "menu" ? qsTr("Close menu") : qsTr("Menu"); onTapped: if (pill.mode === "menu") pill.hide(); else pill.show("menu") }
    }

    // What it could mean: pages that are open, pages you have seen, then the search engine.
    Column {
        id: results
        objectName: "results"
        visible: pill.mode === "address"
        width: pill.barWidth - 124; x: pill.barX + 62
        y: pill.atBottom ? row.y - height - 14 : row.y + pill.bar + 14
        function take(r) { if (r.words) pill.go(r.words); else pill.pick(r.url, r.open === true); }
        Repeater {
            model: pill.list.length
            Item {
                // Nearest the bar is the best match.
                readonly property int at: pill.atBottom ? pill.list.length - 1 - index : index
                readonly property var r: pill.list[at] || ({ title: "", url: "" })
                width: results.width; height: 46
                Rectangle { anchors.fill: parent; radius: 16; color: "white"; opacity: pill.chosen === at ? 0.12 : hit.containsMouse ? 0.06 : 0 }
                Glyph { id: mark; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; name: r.words ? "Search" : r.open ? "Wall" : "Clock"; color: r.open ? Ink.bright : Ink.dim }
                Text { id: t; anchors.verticalCenter: parent.verticalCenter; x: 42; width: Math.min(implicitWidth, parent.width - 54); text: r.title || shell.pretty(r.url || ""); color: Ink.text; font.pixelSize: 15; elide: Text.ElideRight }
                Text { anchors { verticalCenter: parent.verticalCenter; left: t.right; leftMargin: 12; right: parent.right; rightMargin: 14 } visible: !r.words && r.title !== "" && width > 40; text: shell.pretty(r.url || ""); color: Ink.dim; font.pixelSize: 12; font.family: Ink.mono; elide: Text.ElideRight }
                Accessible.role: Accessible.Button
                Accessible.name: r.title || r.url
                Accessible.onPressAction: results.take(r)
                MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: results.take(r) }
            }
        }
        Text { visible: !pill.list.length && !pill.edited && pill.page !== null && pill.page.plain && pill.page.url !== ""; leftPadding: 14; text: qsTr("Not secure: this page came over plain http"); color: Ink.warning; font.pixelSize: 13 }
    }

    // The menu, a site's own settings, and brwsr's.
    Flickable {
        id: sheet
        objectName: "sheet"
        visible: pill.mode === "menu" || pill.mode === "site" || pill.mode === "settings"
        // The margin is inside, so what reaches a little past the words isn't cut off.
        width: Math.min(pill.barWidth, 460)
        x: pill.atRight ? pill.barX + pill.barWidth - width : pill.barX
        readonly property double room: pill.mode === "menu" ? (pill.atBottom ? row.y - 40 : pill.height - row.y - pill.bar - 40) : pill.height - 48
        height: Math.min(room, body.height)
        y: pill.mode === "menu" ? (pill.atBottom ? row.y - height - 16 : row.y + pill.bar + 16) : pill.atBottom ? pill.height - height - 24 : 24
        contentHeight: body.height; contentWidth: width
        boundsBehavior: Flickable.StopAtBounds
        clip: contentHeight > height
        Loader {
            id: body
            x: 14; width: sheet.width - 28
            sourceComponent: pill.mode === "menu" ? menu : pill.mode === "site" ? site : pill.mode === "settings" ? settings : null
            onLoaded: sheet.contentY = 0
        }
    }

    Component {
        id: menu
        Column {
            readonly property bool live: pill.page !== null && pill.page.url !== "" && !pill.page.problem
            Line { visible: parent.live; text: pill.page && pill.page.reading ? qsTr("Leave read mode") : qsTr("Read mode"); onTapped: { pill.page.read(!pill.page.reading); pill.hide(); } }
            Line { objectName: "zapLine"; visible: parent.live; text: qsTr("Zap an element"); onTapped: { pill.hide(); pill.browser.zap(); } }
            Line { visible: parent.live; text: qsTr("Find on page"); onTapped: { pill.hide(); pill.browser.findOpen = true; } }
            Line {
                visible: pill.page !== null && pill.page.url !== ""
                text: pill.page && shell.isPinned(pill.page.host) ? qsTr("Unpin from the first wall") : qsTr("Pin to the first wall")
                onTapped: { shell.pin(pill.page.url, pill.page.title, !shell.isPinned(pill.page.host)); pill.hide(); }
            }
            Line { objectName: "siteLine"; visible: pill.page !== null && pill.page.host !== ""; text: qsTr("This site"); note: pill.page ? pill.page.host + (pill.page.blocked ? "  ·  " + qsTr("%1 blocked").arg(pill.page.blocked) : "") : ""; more: true; onTapped: pill.mode = "site" }
            Line { visible: pill.page !== null; text: qsTr("All pages"); onTapped: { pill.hide(); pill.browser.toWall(); } }
            Line { objectName: "settingsLine"; text: qsTr("Settings"); more: true; onTapped: pill.mode = "settings" }
        }
    }

    Component {
        id: site
        Column {
            id: s
            readonly property string host: pill.page ? pill.page.host : ""
            property var r: shell.rule(host)
            spacing: 2
            Connections { target: shell; function onScriptsChanged() { s.r = shell.rule(s.host); } }
            function set(name, value) { shell.setRule(host, name, value); }
            Head { text: s.host; onBack: pill.mode = "menu" }
            Line { objectName: "cookieLine"; visible: shell.refuseCookies; toggle: true; text: qsTr("Allow cookies"); on: { s.r; return shell.cookiesAllowed(s.host); } note: on ? qsTr("This site can remember you") : qsTr("Refused. Turn on to sign in here"); onTapped: { shell.setCookies(s.host, !on); pill.page.reload(); } }
            Line { toggle: true; text: qsTr("Block ads and trackers"); enabled: shell.adblock; on: shell.adblock && !s.r.adblockOff; note: pill.page && pill.page.blocked ? qsTr("%1 blocked on this page").arg(pill.page.blocked) : ""; onTapped: { s.set("adblockOff", on); pill.page.reload(); } }
            Line { toggle: true; text: qsTr("JavaScript"); on: !s.r.jsOff; onTapped: { s.set("jsOff", on); pill.page.reload(); } }
            Item { width: 1; height: 14 }
            Item {
                width: parent.width; height: 48
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Size"); color: Ink.text; font.pixelSize: 16 }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 2
                    function to(n) { s.set("textZoom", Math.max(50, Math.min(300, n))); if (pill.page.view) pill.page.view.zoomFactor = shell.rule(s.host).textZoom / 100; }
                    Chip { text: "−"; onTapped: parent.to(s.r.textZoom - 10) }
                    Text { width: 52; height: 40; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: s.r.textZoom + "%"; color: Ink.dim; font.pixelSize: 14 }
                    Chip { text: "+"; onTapped: parent.to(s.r.textZoom + 10) }
                }
            }
            Line { toggle: true; text: qsTr("Dark"); on: s.r.dark; onTapped: s.set("dark", !on) }
            Line { toggle: true; text: qsTr("Unstick headers"); on: s.r.unstick; onTapped: { var was = on; s.set("unstick", !was); if (was) pill.page.reload(); } }
            Line { toggle: true; text: qsTr("Hide images"); on: s.r.hideImages; onTapped: s.set("hideImages", !on) }
            Line { toggle: true; text: qsTr("Nakd"); note: on ? qsTr("Stripped of its styling") : ""; on: s.r.nakd; onTapped: { var was = on; s.set("nakd", !was); if (was) pill.page.reload(); } }
            Item { width: 1; height: 10 }
            Choices { x: -10; current: s.r.font; options: [{ id: "Site", label: qsTr("Site's font") }, { id: "Sans", label: qsTr("Sans") }, { id: "Serif", label: qsTr("Serif") }, { id: "Mono", label: qsTr("Mono") }]; onPicked: function(id) { s.set("font", id); } }
            Item { width: 1; height: 10 }
            Repeater {
                model: (s.r.zaps || []).length + (s.r.textZaps || []).length
                Item {
                    readonly property bool isText: index >= s.r.zaps.length
                    readonly property int at: isText ? index - s.r.zaps.length : index
                    width: s.width; height: 40
                    Text { anchors { left: parent.left; right: undo.left; verticalCenter: parent.verticalCenter } text: isText ? "“" + (s.r.textZaps[at] || { t: "" }).t + "”" : s.r.zaps[at] || ""; color: Ink.dim; font.pixelSize: 13; font.family: Ink.mono; elide: Text.ElideMiddle }
                    Chip { id: undo; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: qsTr("Bring back"); onTapped: { shell.unzap(s.host, at, isText); pill.page.reload(); } }
                }
            }
            Line { text: qsTr("Forget all of this"); color: Ink.dim; onTapped: { shell.resetRule(s.host); pill.page.reload(); } }
        }
    }

    Component {
        id: settings
        Column {
            id: g
            spacing: 2
            Head { text: qsTr("Settings"); onBack: pill.mode = "menu" }
            Choices { x: -10; current: shell.searchEngine; options: shell.searchEngines.map(function(e) { return { id: e, label: e }; }); onPicked: function(id) { shell.searchEngine = id; } }
            Line { toggle: true; text: qsTr("Search suggestions"); note: qsTr("Words go to %1 as you type. Addresses never do").arg(shell.searchEngine); on: shell.suggestions; onTapped: shell.suggestions = !on }
            Item { width: 1; height: 14 }
            Line { toggle: true; text: qsTr("Refuse cookies"); note: on ? qsTr("Until you allow a site") : qsTr("Every site may set its own"); on: shell.refuseCookies; onTapped: shell.refuseCookies = !on }
            Line { toggle: true; text: qsTr("Block ads and trackers"); note: qsTr("%1 rules").arg(Number(shell.ruleCount).toLocaleString(Qt.locale(), "f", 0)) + "  ·  " + shell.listsNote; on: shell.adblock; onTapped: shell.adblock = !on }
            Line { text: qsTr("Update the lists"); color: shell.updating ? Ink.dim : Ink.text; enabled: !shell.updating; onTapped: shell.updateLists() }
            Item { width: 1; height: 14 }
            Item {
                width: parent.width; height: 48
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Orb from the edge"); color: Ink.text; font.pixelSize: 16 }
                Item {
                    id: slider
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 150; height: 40
                    readonly property double part: (shell.inset - 24) / 72
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 2; color: Ink.edge }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 9; color: Ink.bright; x: slider.part * (slider.width - width) }
                    MouseArea { anchors.fill: parent; preventStealing: true; function to(m) { shell.inset = 24 + Math.round(Math.max(0, Math.min(1, m.x / width)) * 18) * 4; } onPressed: function(m) { to(m); } onPositionChanged: function(m) { to(m); } }
                }
            }
            Item { width: 1; height: 14 }
            Line {
                property bool sure: false
                text: sure ? qsTr("Clear history, pictures and cookies?") : qsTr("Clear browsing data"); color: sure ? Ink.danger : Ink.text
                note: sure ? qsTr("Tap again. Your choices for each site stay") : ""
                onTapped: { if (!sure) { sure = true; return; } sure = false; pill.browser.clearData(); pill.hide(); }
            }
            Item { width: 1; height: 18; visible: !shell.hub }
            Column {
                visible: !shell.hub
                width: parent.width; spacing: 8
                Repeater {
                    model: pill.browser.shortcutHelp
                    Item { width: g.width; height: 18; Text { text: modelData[1]; color: Ink.dim; font.pixelSize: 13 } Text { anchors.right: parent.right; text: modelData[0]; color: Ink.text; font.pixelSize: 13; font.family: Ink.mono } }
                }
            }
            Text { topPadding: 26; bottomPadding: 8; width: parent.width; wrapMode: Text.WordWrap; color: Ink.faint; font.pixelSize: 12; text: "brwsr " + shell.version + "\n" + shell.engineVersion }
        }
    }
}
