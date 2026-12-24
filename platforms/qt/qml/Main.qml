import QtQuick 2.15
import QtQuick.Window 2.15

Window {
    id: win
    objectName: "window"
    title: current && !onWall ? (current.title || shell.pretty(current.url)) : "brwsr"
    width: 1180; height: 800
    minimumWidth: 320; minimumHeight: 420
    visible: true
    color: Ink.near
    visibility: film || big ? Window.FullScreen : Window.AutomaticVisibility

    property var profile: maker.item
    property var pages: []                  // open pages, oldest first
    property var current: null              // the page in front, or last in front
    property bool onWall: true
    property bool film: false               // a video has the whole screen
    property bool big: false                // F11
    property bool zapping: false
    property bool findOpen: false
    property int lastId: 0
    property var shutPages: []              // addresses, for ctrl+shift+T; gone when brwsr closes
    property var question: null             // what the ask bar is about: {title, note, yes, no, done(ok)}
    property var downloads: []
    readonly property string mod: Qt.platform.os === "osx" ? "⌘" : "Ctrl "
    readonly property var shortcutHelp: [
        [mod + "L", qsTr("Address")], [mod + "T", qsTr("New page")], [mod + "W", qsTr("Close the page")], [mod + "Shift T", qsTr("Reopen it")],
        ["Alt ↑", qsTr("All pages")], [Qt.platform.os === "osx" ? "⌘[ ⌘]" : "Alt ← →", qsTr("Back, forward")], [mod + "R", qsTr("Reload")], ["Ctrl Tab", qsTr("Next page")],
        [mod + "F", qsTr("Find on page")], [mod + "Shift R", qsTr("Read mode")], [mod + "Shift X", qsTr("Zap an element")], [mod + "Shift C", qsTr("Copy the address")],
        [mod + "+ −", qsTr("Size, or how many to a row")], [mod + ",", qsTr("Settings")]
    ]

    Loader {
        id: maker
        source: "engine" + (shell.qt6 ? "6" : "5") + "/Profile.qml"
        onLoaded: {
            item.persistentStoragePath = shell.dataDir + "/engine";
            item.cachePath = shell.dataDir + "/engine/cache";
            // Without the engine's own name in it: that would single brwsr out among Chromium browsers.
            var ua = item.httpUserAgent.replace(/ (Qt[A-Za-z]*WebEngine|brwsr[^\/ ]*)\/[^ ]+/g, "");
            if (shell.hub) ua = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) " + (/Chrome\/[\d.]+/.exec(ua) || ["Chrome/87.0.0.0"])[0] + " Mobile Safari/537.36";
            item.httpUserAgent = ua;
            if (!shell.guard(item)) Qt.quit();   // without its guard brwsr would only be a browser
        }
    }
    Connections { target: maker.item; function onDownloadRequested(item) { win.askDownload(item); } }

    Component.onCompleted: {
        var last = shell.restoreOpen();
        for (var i = 0; i < last.length; i++) { var p = make(); p.pending = last[i]; p.url = last[i]; p.title = shell.titleOf(last[i]); }
        fill();
        if (firstAddress) openText(firstAddress); else wall.forceActiveFocus();
    }
    Connections {
        target: shell
        function onOpenRequested(text) { win.openText(text); }
        function onSitesChanged() { if (!win.listed().length) win.fill(); }
    }

    // ---- pages -------------------------------------------------------------------------

    Component { id: pageMaker; Page { anchors.fill: parent } }

    function make() {
        var p = pageMaker.createObject(stack, { browser: win, pid: ++lastId });
        p.dialogWanted.connect(function(r) { asker.show(r, false, p.host); });
        p.signInWanted.connect(function(r) { asker.show(r, true, p.host); });
        p.menuWanted.connect(function(r) { win.pageMenu(p, r); });
        p.fileWanted.connect(function(r) { if (hub.item) hub.item.pick(r); });
        pages = pages.concat([p]);
        return p;
    }
    function pageOf(id) { for (var i = 0; i < pages.length; i++) if (pages[i].pid === id) return pages[i]; return null; }
    /** Pages on the wall: every one that has an address. */
    function listed() { return pages.filter(function(p) { return p.url !== ""; }); }
    function openList() { return listed().map(function(p) { return { url: p.url, title: p.title }; }); }
    function pagesChanged_() { sync.restart(); }
    Timer { id: sync; interval: 40; onTriggered: win.fill() }

    /** Makes the wall's rows match the open pages, touching only what changed so the rest stay put. */
    function fill() {
        var open = listed(), want = open.length
            ? open.map(function(p) { return { pid: p.pid, host: "", url: p.url, title: "" }; })
            : shell.topSites().map(function(s) { return { pid: 0, host: s.host, url: s.url, title: s.title }; });
        for (var i = 0; i < want.length; i++) {
            if (i < rows.count) { var r = rows.get(i); if (r.pid !== want[i].pid || r.host !== want[i].host || r.title !== want[i].title) rows.set(i, want[i]); }
            else rows.append(want[i]);
        }
        while (rows.count > want.length) rows.remove(rows.count - 1);
        shell.saveOpen(open.map(function(p) { return p.url; }));
    }
    ListModel { id: rows }

    function select(p, from) {
        if (!p) return;
        stopTools();
        var was = current;
        if (was && was !== p && was.shown) { was.behind = true; was.shown = false; was.snap(false, function() { was.behind = false; }); }
        if (from) hero.fly(p, from, true);
        current = p; onWall = false; p.shown = true; p.behind = false;
        p.wake();
        if (p.view) p.view.forceActiveFocus();
    }
    function toWall() {
        if (onWall) return;
        stopTools();
        var p = current;
        if (p && p.view && p.url) {
            p.behind = true;
            p.snap(true, function() { p.behind = false; });
            var i = rowOf(p);
            if (i >= 0) { wall.reveal(i); hero.fly(p, wall.rectOf(i), false); }
        } else if (p && !p.url) close(p);
        if (p) p.shown = false;
        wall.chosen = -1;
        onWall = true;
        wall.forceActiveFocus();
    }
    function rowOf(p) { for (var i = 0; i < rows.count; i++) if (rows.get(i).pid === p.pid) return i; return -1; }
    function close(p) {
        var i = pages.indexOf(p);
        if (i < 0) return;
        var front = p === current;
        if (p.url) shutPages = shutPages.concat([p.url]).slice(-20);
        pages = pages.filter(function(x) { return x !== p; });
        p.shown = false; p.behind = false;
        if (front) {
            current = null;
            var back = p.opener && pages.indexOf(p.opener) >= 0 ? p.opener : null;
            if (!onWall) { if (back) select(back); else { onWall = true; stopTools(); wall.forceActiveFocus(); } }
        }
        fill();
        p.destroy(300);
    }
    /** A page's own window (a link that opens one, a sign-in pop-up). */
    function adopt(request, from) {
        var p = make();
        p.popup = true; p.opener = from;
        p.open();
        if (!p.view) { close(p); return; }
        p.view.backgroundColor = Ink.near;
        select(p);
        request.openIn(p.view);
    }
    function findOpenPage(url) { var k = shell.key(url), l = listed(); for (var i = 0; i < l.length; i++) if (shell.key(l[i].url) === k) return l[i]; return null; }

    /** What was typed: an open page if it is one, else a load. From the wall that is always a page of its own. */
    function go(text, fresh) {
        var url = shell.resolve(text);
        if (!url) return;
        var hit = findOpenPage(url);
        if (hit) { if (hit === current && !onWall) hit.reload(); else select(hit); return; }
        var p = !onWall && current && !fresh ? current : make();
        select(p); p.load(url);
    }
    function openText(text) {
        var url = shell.fromOutside(text);
        if (!url) return;
        var hit = findOpenPage(url);
        if (hit) { select(hit); return; }
        var p = make(); select(p); p.load(url);
    }
    function openBehind(url) { var p = make(); p.url = url; p.pending = url; say(qsTr("On the wall")); }
    function step(n) {
        var l = listed(); if (!l.length) return;
        var i = l.indexOf(current);
        select(l[((i < 0 ? 0 : i + (onWall ? 0 : n)) + l.length) % l.length]);
    }
    function backward() { if (onWall) { if (current) select(current); return; } if (current && !current.back()) toWall(); }
    function act(action) {
        if (!current) return;
        if (action === "Back" || action === "Wall") backward();
        else if (action === "Forward") current.forward();
        else if (action === "Reload") current.reload();
        else if (action === "Share") share(current.url);
    }
    function share(url) {
        if (!url) return;
        if (hub.item) hub.item.share(url); else { shell.copy(url); say(qsTr("Address copied")); }
    }
    function zap() {
        if (!current || onWall || !current.view) return;
        if (current.reading) current.read(false);
        current.zapped = null;
        current.run(shell.zapprScript(current.token), function() {});
        zapping = true;
    }
    function stopTools() {
        if (zapping && current) current.run("window.__brwsrZappr&&__brwsrZappr.stop()");
        zapping = false; findOpen = false;
        pageMenuItem.hide();
    }
    onZappingChanged: if (!zapping && current && current.view) current.view.forceActiveFocus()
    onFindOpenChanged: if (!findOpen && current && current.view && !onWall) current.view.forceActiveFocus()
    function clearData() {
        shell.clearData();
        if (profile) profile.clearHttpCache();
        var l = pages; for (var i = 0; i < l.length; i++) { l[i].picture = ""; l[i].shot = null; }
        shutPages = [];
        say(qsTr("Cleared"));
    }
    function say(text) { if (!text) return; toast.text = text; toast.opacity = 1; quiet.restart(); }
    function siteActions(host, url, title) {
        question = { title: title || host, note: host, yes: shell.isPinned(host) ? qsTr("Unpin") : qsTr("Pin"), no: qsTr("Remove"), done: function(ok) { if (ok) shell.pin(url, title, !shell.isPinned(host)); else shell.hideSite(host); } };
    }

    // ---- questions ---------------------------------------------------------------------

    /** The engine wants to hand a link to another program. */
    function askOutside(url, from) {
        if (question) return;
        question = { title: url.length > 80 ? url.slice(0, 80) + "…" : url, note: qsTr("%1 wants to open this with another program").arg(from), yes: qsTr("Open"), no: qsTr("No"), done: function(ok) { if (ok && !shell.openOutside(url)) win.say(qsTr("Nothing here opens that link")); } };
    }

    /** A page wants to save a file. It may start arriving, paused, in brwsr's own folder; it reaches yours only on yes. */
    function askDownload(item) {
        if (question) return;    // not accepted, so refused
        var name = shell.cleanName(item.suggestedFileName || item.downloadFileName), wait = shell.newToken();
        item.downloadDirectory = shell.waitingDir();
        item.downloadFileName = wait;
        item.accept();
        item.pause();
        downloads = downloads.concat([item]);
        var size = item.totalBytes > 0 ? shell.sizeText(item.totalBytes) + "  ·  " : "";
        function drop() { downloads = downloads.filter(function(d) { return d !== item; }); }
        item.isFinishedChanged.connect(function() {
            if (!item.isFinished) return;
            var ok = item.state === 2;     // completed, in both versions of the engine
            finish(ok);
        });
        var wanted = false, ended = false, good = false;
        function finish(ok) { ended = true; good = ok; if (wanted) keep(); }
        function keep() {
            drop();
            if (!good) { shell.dropDownload(wait); win.say(qsTr("Couldn't save %1").arg(name)); return; }
            var path = shell.keepDownload(wait, name);
            if (!path) win.say(qsTr("Couldn't save %1").arg(name));
            else if (hub.item) hub.item.hand(path);
            else win.say(qsTr("Saved to Downloads"));
        }
        question = {
            title: name, note: size + shell.hostOf(item.url ? item.url.toString() : "") , yes: qsTr("Save"), no: qsTr("Don't save"),
            done: function(ok) {
                if (ok) { wanted = true; if (ended) keep(); else { item.resume(); win.say(qsTr("Saving")); } }
                else { item.cancel(); drop(); shell.dropDownload(wait); }
            }
        };
    }

    function pageMenu(p, r) {
        var out = [], link = r.linkUrl ? r.linkUrl.toString() : "", media = r.mediaUrl ? r.mediaUrl.toString() : "", picked = r.selectedText;
        function add(text, run) { out.push({ text: text, run: run }); }
        if (link && shell.isWeb(link)) {
            add(qsTr("Open as a new page"), function() { var n = win.make(); win.select(n); n.load(link); });
            add(qsTr("Open on the wall"), function() { win.openBehind(link); });
            add(qsTr("Copy link"), function() { shell.copy(link); });
        }
        if (media && shell.isWeb(media) && r.mediaType === 1) {
            add(qsTr("Open picture"), function() { var n = win.make(); win.select(n); n.load(media); });
            add(qsTr("Copy picture address"), function() { shell.copy(media); });
        }
        if (r.isContentEditable) { add(qsTr("Cut"), function() { p.view.cut(); }); }
        if (picked) {
            add(qsTr("Copy"), function() { shell.copy(picked); });
            if (picked.length < 200) add(qsTr("Search for “%1”").arg(picked.length > 18 ? picked.slice(0, 18) + "…" : picked), function() { var n = win.make(); win.select(n); n.load(shell.searchUrl(picked)); });
        }
        if (r.isContentEditable) { add(qsTr("Paste"), function() { p.view.paste(); }); add(qsTr("Select all"), function() { p.view.selectAll(); }); }
        if (!out.length) {
            add(qsTr("Back"), function() { win.backward(); });
            if (p.canGoForward) add(qsTr("Forward"), function() { p.forward(); });
            add(qsTr("Reload"), function() { p.reload(); });
            add(qsTr("Copy address"), function() { shell.copy(p.url); });
            add(qsTr("Zap an element"), function() { win.zap(); });
        }
        pageMenuItem.show(out, r.x === undefined ? r.position.x : r.x, r.y === undefined ? r.position.y : r.y);
    }

    // ---- what is on screen, back to front ------------------------------------------------

    Item {
        id: room
        anchors.fill: parent
        // The keyboard on a phone pushes everything up; its size may come in the screen's own dots.
        anchors.bottomMargin: {
            if (!shell.hub || !Qt.inputMethod.visible) return 0;
            var h = Qt.inputMethod.keyboardRectangle.height;
            return h > win.height * 0.62 ? h / Screen.devicePixelRatio : h;
        }

        Item { id: stack; objectName: "stack"; anchors.fill: parent }

        Wall {
            id: wall
            anchors.fill: parent
            browser: win; model: rows
            visible: opacity > 0
            opacity: win.onWall ? 1 : 0
            enabled: win.onWall
            focus: true
            Behavior on opacity { NumberAnimation { duration: 170 } }
            onOpened: function(i, from) {
                var r = rows.get(i);
                if (r.pid > 0) { win.select(win.pageOf(r.pid), from); return; }
                var p = win.make(); win.select(p, from); p.load(r.url);
            }
            onClosed: function(i) { win.close(win.pageOf(rows.get(i).pid)); }
            onTyped: function(t) { pill.page = null; pill.show("address", t); }
        }

        // A tile growing into its page, or a page folding back into its tile.
        Image {
            id: hero
            property rect small
            visible: move.running
            source: ""
            fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop
            cache: false
            property double t: 0
            x: small.x * (1 - t); y: small.y * (1 - t)
            width: small.width + (room.width - small.width) * t; height: small.height + (room.height - small.height) * t
            opacity: move.opening && t > 0.7 ? (1 - t) / 0.3 : 1
            NumberAnimation { id: move; property bool opening: true; target: hero; property: "t"; duration: 230; easing.type: Easing.OutCubic; onStopped: hero.source = "" }
            function fly(p, from, open) {
                var saved = shell.picture(p.host, "page", true);
                source = p.picture.toString() ? p.picture : saved ? shell.fileUrl(saved) : "";
                small = from; move.opening = open;
                move.from = open ? 0 : 1; move.to = open ? 1 : 0;
                move.restart();
            }
        }

        // While the wall is up its pages take turns being drawn beneath it, so the tiles stay live.
        Timer {
            property int turn: 0
            interval: shell.refreshMillis()
            running: win.onWall && win.active && !pill.mode
            repeat: true
            onTriggered: {
                var l = win.pages.filter(function(p) { return p.view && p.url && !p.pending && !p.problem; });
                if (!l.length) return;
                var p = l[turn++ % l.length];
                p.behind = true;
                portrait.page = p; portrait.restart();
            }
        }
        Timer { id: portrait; property var page: null; interval: 500; onTriggered: { var p = page; if (!p || !win.onWall) { if (p && !p.shown) p.behind = false; return; } p.snap(false, function() { p.behind = false; }); } }

        Loader { active: win.zapping; anchors.fill: parent; sourceComponent: Item { ZapBar { page: win.current; onDone: win.stopTools() } } }

        Loader { active: win.findOpen; anchors.fill: parent; sourceComponent: Item { FindBar { page: win.current; onDone: win.findOpen = false } } }

        Orb {
            id: orb
            visible: !win.film && !pill.mode && !win.zapping && !win.findOpen && !win.question && !asker.visible
            onPage: !win.onWall && win.current !== null
            icon: win.current ? win.current.icon : ""
            letter: win.current ? shell.displayName(win.current.host).charAt(0) : ""
            progress: win.current ? win.current.progress : 100
            plain: onPage && win.current.plain
            canGoBack: win.current !== null && (win.current.canGoBack || win.current.reading || win.current.problem !== null)
            canGoForward: win.current !== null && win.current.canGoForward
            onTapped: { pill.page = win.onWall ? null : win.current; pill.show("address"); }
            onPulled: function(a) { win.act(a); }
        }

        Pill {
            id: pill
            anchors.fill: parent
            browser: win
            onGo: function(t) { hide(); win.go(t, !page); }
            onPick: function(url, open) { hide(); var hit = win.findOpenPage(url); if (hit) win.select(hit); else win.go(url, !page); }
            onClosed: if (win.onWall) wall.forceActiveFocus(); else if (win.current && win.current.view) win.current.view.forceActiveFocus()
        }

        Loader {
            active: win.question !== null
            anchors.fill: parent
            sourceComponent: Item {
                focus: true
                Component.onCompleted: forceActiveFocus()
                AskBar { title: win.question.title; note: win.question.note; yes: win.question.yes; no: win.question.no; onAnswered: function(ok) { win.settle(ok); } }
                Keys.onEscapePressed: win.settle(false)
            }
        }
        PageMenu { id: pageMenuItem; anchors.fill: parent }
        Question { id: asker; anchors.fill: parent }

        Text {
            id: toast
            objectName: "toast"
            anchors.horizontalCenter: parent.horizontalCenter
            y: shell.corner.indexOf("Bottom") === 0 ? room.height - height - 40 : 40
            opacity: 0; visible: opacity > 0
            color: Ink.text; font.pixelSize: 14
            leftPadding: 20; rightPadding: 20; topPadding: 11; bottomPadding: 11
            Rectangle { anchors.fill: parent; z: -1; radius: height / 2; color: "#F016161A" }
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Timer { id: quiet; interval: 1900; onTriggered: toast.opacity = 0 }
        }

        Loader { id: hub; active: shell.hub; anchors.fill: parent; source: shell.hub ? "Hub.qml" : ""; onLoaded: item.browser = win }
    }
    /** Removing a site from the first wall is "no" there and must not happen on Escape. */
    function settle(ok) { var q = question; question = null; if (q) q.done(ok); }

    // ---- the keyboard --------------------------------------------------------------------

    Shortcut { sequences: ["Ctrl+L", "F6", "Alt+D"]; onActivated: { pill.page = win.onWall ? null : win.current; pill.show("address"); } }
    Shortcut { sequences: [StandardKey.AddTab, "Ctrl+N"]; onActivated: { win.toWall(); pill.page = null; pill.show("address"); } }
    Shortcut { sequences: ["Ctrl+W", "Ctrl+F4"]; onActivated: { if (!win.onWall && win.current) win.close(win.current); } }
    Shortcut { sequence: "Ctrl+Shift+T"; onActivated: { var l = win.shutPages; if (!l.length) return; var u = l[l.length - 1]; win.shutPages = l.slice(0, -1); win.openText(u); } }
    Shortcut { sequences: ["Alt+Left", StandardKey.Back, "Back"]; onActivated: win.backward() }
    Shortcut { sequences: ["Alt+Right", StandardKey.Forward, "Forward"]; onActivated: if (win.current && !win.onWall) win.current.forward() }
    Shortcut { sequences: ["Alt+Up", "Alt+Home", "Ctrl+Shift+A"]; onActivated: { if (win.onWall && win.current) win.select(win.current); else win.toWall(); } }
    Shortcut { sequences: ["Ctrl+R", "F5"]; onActivated: if (win.current && !win.onWall) win.current.reload() }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; onActivated: win.step(1) }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+Shift+Backtab", "Ctrl+PgUp"]; onActivated: win.step(-1) }
    Shortcut { sequence: "Ctrl+F"; onActivated: if (win.current && win.current.view && !win.onWall) { win.stopTools(); win.findOpen = true; } }
    Shortcut { sequence: "Ctrl+Shift+R"; onActivated: if (win.current && win.current.view && !win.onWall) win.current.read(!win.current.reading) }
    Shortcut { sequence: "Ctrl+Shift+X"; onActivated: if (win.zapping) win.stopTools(); else win.zap() }
    Shortcut { sequence: "Ctrl+Shift+C"; onActivated: if (win.current && !win.onWall) { shell.copy(win.current.url); win.say(qsTr("Address copied")); } }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.size(1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.size(-1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.size(0) }
    Shortcut { sequence: "Ctrl+,"; onActivated: { pill.page = win.onWall ? null : win.current; pill.show("settings"); } }
    Shortcut { sequence: "F11"; onActivated: win.big = !win.big }
    Shortcut { sequence: "Escape"; enabled: win.film || win.zapping; onActivated: { if (win.zapping) win.stopTools(); else if (win.current && win.current.view) win.current.view.fullScreenCancelled(); } }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }

    function size(n) {
        if (onWall) { wall.density(function() { shell.cols = n === 0 ? 3 : shell.cols - n; }); return; }
        if (!current || !current.view) return;
        var z = n === 0 ? 100 : Math.max(50, Math.min(300, shell.rule(current.host).textZoom + n * 10));
        shell.setRule(current.host, "textZoom", z);
        current.view.zoomFactor = z / 100;
        say(z + "%");
    }
    onClosing: shell.saveOpen(listed().map(function(p) { return p.url; }))
}
