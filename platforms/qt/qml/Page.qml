import QtQuick 2.15

// One page. The web view behind it is made when the page is first opened: pages brought back from
// last time are only a card on the wall until then.
Item {
    id: page
    objectName: "page"
    property var browser
    property int pid
    property string url
    property string title
    readonly property string host: shell.hostOf(url)
    property url icon
    property int progress: 100
    property bool canGoBack: false
    property bool canGoForward: false
    /** Why the page isn't there: {kind: "certificate"|"plain"|"failed", url, detail, canContinue}. */
    property var problem: null
    property bool reading: false
    property int blocked: 0
    property string pending
    property bool popup: false
    property var opener: null
    property var zapped: null           // what Zappr has selected: {desc, similarCount}
    property var shot: null             // keeps the grabbed picture alive
    property url picture
    property bool shown: false          // the page in front
    property bool behind: false         // drawn under the wall for a moment, to have its picture taken
    property string going               // where it is on its way to
    property double lastCrash: 0
    readonly property string token: shell.newToken()
    readonly property var view: loader.item
    readonly property bool plain: shell.isPlain(url)

    signal dialogWanted(var request)
    signal menuWanted(var request)
    signal fileWanted(var request)
    signal signInWanted(var request)

    visible: shown || behind

    Loader { id: loader; anchors.fill: parent }

    function open() {
        if (view) return;
        loader.setSource("engine" + (shell.qt6 ? "6" : "5") + "/Engine.qml", { "profile": browser.profile });
        if (loader.status !== Loader.Ready) { problem = { kind: "failed", url: url, detail: qsTr("The web engine could not start."), canContinue: false }; return; }
        var s = view.settings;
        s.javascriptCanAccessClipboard = false;
        s.localContentCanAccessRemoteUrls = false;
        s.localContentCanAccessFileUrls = false;
        s.allowRunningInsecureContent = false;
        s.allowGeolocationOnInsecureOrigins = false;
        s.hyperlinkAuditingEnabled = false;
        s.pluginsEnabled = false;
        s.dnsPrefetchEnabled = false;
        s.webRTCPublicInterfacesOnly = true;
        s.screenCaptureEnabled = false;
        s.playbackRequiresUserGesture = true;
        s.fullScreenSupportEnabled = true;
        s.focusOnNavigationEnabled = false;
        s.errorPageEnabled = false;       // refusals are ours to explain, below
        // At 1 the engine drops links to other programs without a word. At 2 it asks onNavigationRequested,
        // and for a person's click only; that always refuses, then brwsr asks and opens the link itself.
        s.unknownUrlSchemePolicy = 2;
        view.install(shell.pageScripts(token));
    }

    function load(address) {
        if (!shell.isWeb(address) && address !== "about:blank") return;
        problem = null; reading = false; pending = "";
        url = address; going = address;
        open();
        if (!view) return;
        view.backgroundColor = Ink.near;
        dress(address);
        progress = 5;
        view.url = address;
    }
    function wake() { if (pending) load(pending); }
    function dress(address) {
        var r = shell.rule(shell.hostOf(address));
        view.settings.javascriptEnabled = !r.jsOff;
        view.zoomFactor = r.textZoom / 100;
    }
    function reload() {
        reading = false;
        if (problem) load(shell.upgradedFrom(problem.url) || problem.url);
        else if (pending) wake();
        else if (view) { dress(url); view.reload(); }
    }
    /** False when there is nothing behind this page. */
    function back() {
        if (reading) { read(false); return true; }
        if (problem) {
            // A refused page never took the place of the one before it, so that one is still there.
            problem = null;
            var under = view ? view.url.toString() : "";
            if (shell.isWeb(under) && under !== url) { url = under; return true; }
        }
        if (view && view.canGoBack) { view.goBack(); return true; }
        return false;
    }
    function forward() { if (view && view.canGoForward) { problem = null; reading = false; view.goForward(); } }
    function run(code, done) { if (view) view.runJavaScript(code, view.ours, done || function() {}); }
    function read(on) {
        if (!on) { reading = false; run("window.__brwsrReader&&__brwsrReader.close()"); return; }
        run(shell.readerScript(), function(r) {
            if (r === "on") page.reading = true;
            else page.browser.say(r === "none" ? qsTr("No article found on this page") : qsTr("Read mode needs JavaScript on for this site"));
        });
    }
    function fail(kind, address, detail, canContinue) {
        problem = { kind: kind, url: address, detail: detail, canContinue: canContinue };
        url = address; progress = 100;
    }
    /** Takes the page's picture for the wall. [keep] also saves it as the site's. */
    function snap(keep, done) {
        var after = done || function() {};
        if (!view || problem || !visible || width < 1 || !shell.isWeb(url)) { after(); return; }
        var h = host, w = Math.min(720, width);
        var ok = view.grabToImage(function(r) {
            page.shot = r; page.picture = r.url;
            if (keep && h) r.saveToFile(shell.picture(h, "page", false));
            after();
        }, Qt.size(w, Math.round(w * height / width)));
        if (!ok) after();
    }
    /** Something changed about how pages are treated: put it in now, and for every later page. */
    function rearm() {
        if (!view) return;
        var s = shell.pageScripts(token);
        view.install(s);
        if (pending || problem) return;
        for (var i = 0; i < s.length; i++) if (s[i].name === "page" || s[i].name === "sites") run(s[i].code);
        run(shell.siteCss(host));
    }

    function hear(text) {
        var m = shell.message(text, token);
        if (!m.kind) return;
        if (m.kind === "start") run(shell.siteCss(shell.hostOf(view.url.toString())));
        else if (m.kind === "survey") { var css = shell.surveyCss(host, m.body); if (css) run(css); }
        else if (m.kind === "wall" && shown) browser.toWall();
        else if (m.kind === "zappr") zapped = m.body.type === "select" ? m.body : null;
    }

    function explain(code) {
        switch (code) {
        case -105: case -137: return qsTr("No site was found at this address, or you're offline.");
        case -106: return qsTr("You're offline.");
        case -102: return qsTr("The site refused the connection.");
        case -7: case -118: return qsTr("The site took too long to answer.");
        case -310: return qsTr("The site keeps sending the page in circles. It may need cookies: allow them for this site and reload.");
        }
        return qsTr("The page couldn't be opened.");
    }

    onUrlChanged: browser.pagesChanged_()
    onTitleChanged: browser.pagesChanged_()

    Timer {
        // A page nobody is looking at stops working after a minute, unless it is playing something.
        interval: 60000
        running: page.view && !page.visible && !page.view.recentlyAudible && page.view.lifecycleState === page.view.active
        onTriggered: page.view.lifecycleState = page.view.frozen
    }

    Connections {
        target: shell
        function onBlockedOn(pageUrl) { if (page.view && pageUrl === page.view.url.toString()) page.blocked++; }
        function onScriptsChanged() { rearmSoon.restart(); }
    }
    Timer { id: rearmSoon; interval: 60; onTriggered: page.rearm() }
    Timer { id: pictureSoon; interval: 1200; onTriggered: if (page.shown) page.snap(true) }

    Connections {
        target: page.view
        ignoreUnknownSignals: true

        function onUrlChanged() {
            var u = page.view.url.toString();
            if (page.problem && u !== page.url) return;
            if (shell.isWeb(u)) page.url = u;
        }
        function onTitleChanged() {
            var t = page.view.title;
            // Until a page names itself the engine gives its address.
            page.title = shell.pretty(t) === shell.pretty(page.url) ? "" : t;
            if (page.title) shell.titled(page.url, page.title);
        }
        function onIconChanged() { page.icon = page.view.icon; }
        function onCanGoBackChanged() { page.canGoBack = page.view.canGoBack; }
        function onCanGoForwardChanged() { page.canGoForward = page.view.canGoForward; }
        function onLoadProgressChanged() { page.progress = page.view.loadProgress; }

        function onNavigationRequested(request) {
            var v = page.view, u = request.url.toString(), type = request.navigationType, main = request.isMainFrame;
            if (u === "about:blank" || (!main && /^(about|blob|data):/i.test(u))) return;
            var kind = shell.classify(u, type === v.tappedLink);
            if (kind === "blocked") { v.refuse(request); return; }
            if (kind === "external") { v.refuse(request); if (page.shown) page.browser.askOutside(u, page.host); return; }
            if (!main) return;
            // Jumps into ad networks: ones nobody clicked for, and pop-ups that turn out to be one.
            if (shell.isAdJump(u, page.host)) {
                if (page.popup && !page.url) { v.refuse(request); Qt.callLater(page.browser.close, page); return; }
                if (type !== v.tappedLink && type !== v.redirect && type !== v.goingBack && u !== page.going) { v.refuse(request); return; }
            }
            var r = shell.rule(shell.hostOf(u));
            if (v.settings.javascriptEnabled === r.jsOff) {
                // The switch only counts for a load that starts after it.
                if (type === v.goingBack || type === v.reloading) v.settings.javascriptEnabled = !r.jsOff;
                else { v.refuse(request); Qt.callLater(page.load, u); return; }
            }
            page.going = u;
        }

        function onLoadingChanged(info) {
            var v = page.view, u = info.url.toString();
            if (info.status === 0) {           // started
                if (page.problem && page.problem.url !== u) page.problem = null;
                page.reading = false; page.zapped = null; page.blocked = 0;
                if (page.browser.zapping && page.shown) page.browser.zapping = false;
            } else if (info.status === 2) {    // done
                page.progress = 100;
                // Pages that set no background expect white, as in every other browser.
                v.backgroundColor = "white";
                v.zoomFactor = shell.rule(page.host).textZoom / 100;
                if (shell.isWeb(u)) shell.visited(u, page.title);
                pictureSoon.restart();
            } else if (info.status === 1) {    // stopped
                page.progress = 100;
            } else if (info.status === 3) {    // failed
                page.progress = 100;
                if (!shell.isWeb(u)) return;   // a link to another program, refused above
                if (info.errorCode === -3) { // given up, by a download or a newer address
                    var there = v.url.toString();
                    if (page.popup && !shell.isWeb(there)) Qt.callLater(page.browser.close, page);
                    return;
                }
                if (info.errorDomain === v.httpDomain && info.errorCode >= 400) { v.backgroundColor = "white"; return; }  // the site's own error page
                var was = shell.upgradedFrom(u);
                if (info.errorDomain === v.certificateDomain) page.fail("certificate", u, info.errorString, was !== "");
                else if (was && info.errorDomain !== v.dnsDomain) page.fail("plain", u, shell.hostOf(u), true);
                else page.fail("failed", u, page.explain(info.errorCode), false);
            }
        }

        // Never past a bad certificate, and nobody is asked.
        function onCertificateError(error) { error.rejectCertificate(); }

        function onJavaScriptConsoleMessage(level, message, line, source) { if (message.indexOf("brwsr:") === 0) page.hear(message); }
        function onWindowWanted(request, tapped) { if (tapped && page.shown) page.browser.adopt(request, page); }
        // A page may close itself only if a page opened it.
        function onWindowCloseRequested() { if (page.popup) Qt.callLater(page.browser.close, page); }
        function onFullScreenRequested(request) { if (page.shown || !request.toggleOn) { request.accept(); page.browser.film = request.toggleOn; } }
        // Only the page you are looking at may put a question in front of you.
        function onJavaScriptDialogRequested(request) { request.accepted = true; if (page.shown) page.dialogWanted(request); else request.dialogReject(); }
        function onAuthenticationDialogRequested(request) { request.accepted = true; if (page.shown) page.signInWanted(request); else request.dialogReject(); }
        function onContextMenuRequested(request) { request.accepted = true; page.menuWanted(request); }
        function onFileDialogRequested(request) { if (shell.hub) { request.accepted = true; page.fileWanted(request); } }
        function onRenderProcessTerminated(status, code) {
            if (status === 0) return;
            var now = Date.now(), again = now - page.lastCrash < 10000;
            page.lastCrash = now;
            page.reading = false; page.zapped = null;
            if (again) page.fail("failed", page.url, qsTr("This page keeps crashing."), false);
            else if (page.shown) Qt.callLater(page.reload);
        }
    }

    // Why there is no page.
    Rectangle {
        anchors.fill: parent
        visible: page.problem !== null
        color: Ink.near
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true; } }
        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 420)
            spacing: 14
            readonly property string kind: page.problem ? page.problem.kind : ""
            Text {
                width: parent.width; wrapMode: Text.WordWrap; color: Ink.text; font.pixelSize: 24; font.weight: Font.DemiBold
                text: parent.kind === "certificate" ? qsTr("This may not be the real site") : parent.kind === "plain" ? qsTr("No secure connection") : qsTr("Nothing here")
            }
            Text { width: parent.width; elide: Text.ElideRight; color: Ink.dim; font.pixelSize: 13; font.family: Ink.mono; text: page.problem ? shell.pretty(page.problem.url) : "" }
            Text {
                width: parent.width; wrapMode: Text.WordWrap; color: Ink.text; font.pixelSize: 15; lineHeight: 1.35
                text: parent.kind === "certificate" ? qsTr("Its certificate can't be trusted. brwsr didn't open it.")
                    : parent.kind === "plain" ? qsTr("%1 doesn't answer over https. Without it, anyone on the network can read or change this page.").arg(page.problem.detail)
                    : page.problem ? page.problem.detail : ""
            }
            Row {
                spacing: 8; topPadding: 10
                Chip { objectName: "retry"; text: qsTr("Try again"); accent: true; onTapped: page.reload() }
                Chip {
                    objectName: "goPlain"; visible: page.problem !== null && page.problem.canContinue === true; text: qsTr("Open without https")
                    onTapped: { var u = shell.upgradedFrom(page.problem.url); if (!u) return; shell.allowPlainHttp(u); page.load(u); }
                }
            }
        }
    }
}
