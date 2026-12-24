import Observation
import SwiftUI
import UIKit
import WebKit

struct Problem: Equatable {
    enum Kind { case certificate, plain, failed }
    let kind: Kind
    let url: String
    let detail: String
    /// The http address the user may still choose to open, when there is one.
    var http = ""
}

/// What Zappr has selected on the page.
struct Zapped: Equatable { let desc: String; let alike: Int }

/// One page. The web view behind it is made when the page is first opened: pages brought back from
/// last time are only a card on the wall until then.
@MainActor @Observable
final class Page: NSObject, Identifiable {
    let id = UUID()
    /// Rules, scripts and messages live here, apart from the page's own.
    static let ours = WKContentWorld.world(name: "brwsr")

    var url = ""
    var title = ""
    var progress = 1.0
    var canGoBack = false
    var canGoForward = false
    var problem: Problem?
    var reading = false
    var icon: UIImage?
    var picture: UIImage?
    var zapped: Zapped?
    var pending = ""
    var opener: Page?
    var popup = false
    /// What the page has behind it.
    var ground = UIColor(Ink.near)
    var light: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        return ground.getRed(&r, green: &g, blue: &b, alpha: nil) && 0.3 * r + 0.59 * g + 0.11 * b > 0.55
    }

    @ObservationIgnored private(set) var web: WKWebView?
    @ObservationIgnored let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    @ObservationIgnored unowned let browser: Browser
    @ObservationIgnored private var watch: [NSKeyValueObservation] = []
    @ObservationIgnored private var going = ""
    @ObservationIgnored private var cookieless = false   // asked for with its cookies refused
    @ObservationIgnored private var upgraded: [String: String] = [:]   // https address -> the http one asked for
    @ObservationIgnored private var lastCrash = Date.distantPast
    @ObservationIgnored fileprivate var downloads: [WKDownload: String] = [:]

    var host: String { BRCore.host(of: url) }
    var plain: Bool { url.lowercased().hasPrefix("http://") }
    var name: String { title.isEmpty ? BRCore.displayName(host) : title }

    init(_ browser: Browser) { self.browser = browser }

    @discardableResult
    func open(_ given: WKWebViewConfiguration? = nil) -> WKWebView {
        if let web { return web }
        let c = given ?? WKWebViewConfiguration()
        c.userContentController = WKUserContentController()
        c.userContentController.add(Ear(self), contentWorld: Self.ours, name: "brwsr")
        c.preferences.javaScriptCanOpenWindowsAutomatically = false
        c.preferences.isElementFullscreenEnabled = true
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = .all
        c.upgradeKnownHostsToHTTPS = true
        let w = WKWebView(frame: .zero, configuration: c)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = false   // the orb does this, the same way on every platform
        w.isOpaque = false
        w.backgroundColor = UIColor(Ink.near)
        w.underPageBackgroundColor = UIColor(Ink.near)
        w.overrideUserInterfaceStyle = .dark            // sites that have a dark look give that one, whatever the clock is doing
        #if DEBUG
        w.isInspectable = true
        #endif
        watch = [
            w.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { self?.named(w.title ?? "") } },
            w.observe(\.estimatedProgress) { [weak self] w, _ in MainActor.assumeIsolated { self?.progress = w.estimatedProgress } },
            w.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack } },
            w.observe(\.underPageBackgroundColor) { [weak self] w, _ in MainActor.assumeIsolated { self?.grounded(w) } },
            w.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoForward = w.canGoForward } },
            w.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { self?.moved(w.url?.absoluteString ?? "") } },
        ]
        web = w
        arm()
        return w
    }

    /// Puts in the scripts and rule lists as they are now. Pages opened later get these; [live] also re-dresses this one.
    func arm(live: Bool = false) {
        guard let u = web?.configuration.userContentController else { return }
        let scripts = browser.core.pageScripts(token: token)
        u.removeAllUserScripts()
        for s in scripts {
            u.addUserScript(WKUserScript(source: s.code, injectionTime: .atDocumentStart, forMainFrameOnly: s.mainFrameOnly, in: s.inPage ? .page : Self.ours))
        }
        block(for: going.isEmpty ? url : going)
        guard live, pending.isEmpty, problem == nil, !url.isEmpty else { return }
        run(scripts[2].code)
        run(scripts[3].code)
        run(browser.core.siteCss(host))
    }

    /// Ads and cookies are per site, so the lists go in or out as the page moves between sites.
    private func block(for address: String) {
        guard let u = web?.configuration.userContentController else { return }
        u.removeAllContentRuleLists()
        if browser.core.adblock(on: BRCore.host(of: address)) { for l in browser.lists.compiled { u.add(l) } }
        if !browser.core.cookiesAllowed(BRCore.host(of: address)), let c = browser.cookieRules { u.add(c) }
    }

    /// [again]: from the site itself, not from what is still in memory.
    func load(_ address: String, again: Bool = false) {
        guard BRCore.isWeb(address) else { return }
        var to = address
        let better = browser.plainOk.contains(BRCore.host(of: address)) ? "" : BRCore.upgrade(address)
        if !better.isEmpty { upgraded[better] = address; to = better }
        problem = nil; reading = false; pending = ""
        url = to; going = to; progress = 0.05
        guard let u = URL(string: to) ?? URL(string: to, encodingInvalidCharacters: true) else {
            problem = Problem(kind: .failed, url: to, detail: "This isn't an address brwsr can open.")
            return
        }
        let w = open()
        block(for: to)
        browser.followCookies()
        var r = URLRequest(url: u, cachePolicy: again ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy)
        r.setValue("1", forHTTPHeaderField: "Sec-GPC")
        r.setValue("1", forHTTPHeaderField: "DNT")
        w.load(r)
    }
    func wake() { if !pending.isEmpty { load(pending) } }
    func reload() {
        reading = false
        if let p = problem { load(upgraded[p.url] ?? p.url) }
        else if !pending.isEmpty { wake() }
        // WebKit reloads with the request it made before, which still says "no cookies". A site allowed since needs a new one.
        else if cookieless, browser.core.cookiesAllowed(host) { load(url, again: true) }
        else { block(for: url); web?.reload() }
    }
    func openPlain() {
        guard let p = problem, !p.http.isEmpty else { return }
        browser.plainOk.insert(BRCore.host(of: p.http))
        load(p.http)
    }
    /// False when there is nothing behind this page.
    func back() -> Bool {
        if reading { read(false); return true }
        if problem != nil {
            problem = nil
            // A refused page never took the place of the one before it, so that one is still there.
            if let under = web?.url?.absoluteString, BRCore.isWeb(under), under != url { url = under; return true }
        }
        guard let w = web, w.canGoBack else { return false }
        w.goBack()
        return true
    }
    func forward() { if web?.canGoForward == true { problem = nil; reading = false; web?.goForward() } }

    func run(_ code: String, _ done: ((Any?) -> Void)? = nil) {
        guard !code.isEmpty, let w = web else { return }
        w.evaluateJavaScript(code, in: nil, in: Self.ours) { r in done?(try? r.get()) }
    }
    func read(_ on: Bool) {
        guard on else { reading = false; run("window.__brwsrReader&&__brwsrReader.close()"); return }
        run(browser.core.readerScript) { [weak self] r in
            switch r as? String {
            case "on": self?.reading = true
            case "none": self?.browser.say("No article found on this page")
            default: self?.browser.say("Read mode needs JavaScript on for this site")
            }
        }
    }

    /// The page's card on the wall. [keep] also saves it as the site's picture.
    func snap(keep: Bool = false) async {
        guard let w = web, problem == nil, w.window != nil, w.bounds.width > 0, BRCore.isWeb(url) else { return }
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = 420
        c.afterScreenUpdates = false
        let h = host
        guard let i = try? await w.takeSnapshot(configuration: c) else { return }
        picture = i
        if keep { browser.pictures.save(i, h, "page") }
    }

    private func grounded(_ w: WKWebView) {
        let c = w.underPageBackgroundColor ?? UIColor(Ink.near)
        if c != ground { ground = c }
    }
    private func named(_ t: String) {
        title = t
        if !t.isEmpty { browser.core.titled(url, title: t) }
    }
    private func moved(_ u: String) {
        guard BRCore.isWeb(u), problem == nil || u == url else { return }
        let from = host
        url = u
        if host != from { icon = nil }
        browser.changed()
    }

    fileprivate func hear(_ text: String) {
        var body: NSString?
        guard let kind = BRCore.message(text, token: token, body: &body), let body = body as String? else { return }
        switch kind {
        case "start": run(browser.core.siteCss(BRCore.host(of: web?.url?.absoluteString ?? url)))
        case "survey": run(browser.core.surveyCss(host, keys: body))
        case "wall": if browser.front === self { browser.toWall() }
        case "zappr":
            let o = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
            zapped = (o?["type"] as? String) == "select" ? Zapped(desc: o?["desc"] as? String ?? "", alike: o?["similarCount"] as? Int ?? 0) : nil
        default: break
        }
    }

    func shut() {
        watch = []
        web?.stopLoading()
        web?.configuration.userContentController.removeAllScriptMessageHandlers()
        web?.removeFromSuperview()
        web = nil
    }
}

/// WebKit keeps its message handlers alive; this keeps it from keeping the page alive too.
private final class Ear: NSObject, WKScriptMessageHandler {
    weak var page: Page?
    init(_ p: Page) { page = p }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let t = m.body as? String else { return }
        page?.hear(t)
    }
}

extension Page: WKNavigationDelegate {
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, preferences p: WKWebpagePreferences, decisionHandler done: @escaping @MainActor (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        let u = a.request.url?.absoluteString ?? ""
        let main = a.targetFrame?.isMainFrame ?? true
        if u == "about:blank" || (!main && ["about", "blob", "data"].contains(a.request.url?.scheme?.lowercased() ?? "")) { return done(.allow, p) }
        let tapped = a.navigationType == .linkActivated
        switch BRCore.classify(u, tapped: tapped) {
        case 0: break
        case 1:
            if browser.front === self { browser.askOutside(u, from: host) }
            return done(.cancel, p)
        default: return done(a.shouldPerformDownload ? .download : .cancel, p)
        }
        if a.shouldPerformDownload { return done(.download, p) }
        guard main else { return done(.allow, p) }
        // Jumps into ad networks: ones nobody tapped for, and pop-ups that turn out to be one.
        if u != going, browser.core.isAdJump(u, from: host) {
            if popup, url.isEmpty { done(.cancel, p); browser.close(self); return }
            if a.navigationType == .other { return done(.cancel, p) }
        }
        let h = BRCore.host(of: u)
        let better = browser.plainOk.contains(h) ? "" : BRCore.upgrade(u)
        if !better.isEmpty {
            done(.cancel, p)
            // The https page answered by sending us back to http: there is no https to be had.
            if upgraded[better] == u, going == better { problem = Problem(kind: .plain, url: better, detail: h, http: u) } else { load(u) }
            return
        }
        going = u
        block(for: u)
        cookieless = !browser.core.cookiesAllowed(h)
        p.allowsContentJavaScript = !(browser.core.rule(for: h)["jsOff"] as? Bool ?? false)
        browser.followCookies(as: h) { done(.allow, p) }
    }

    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler done: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        let attached = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") ?? false
        done(attached || !r.canShowMIMEType ? .download : .allow)
    }
    func webView(_ w: WKWebView, navigationAction a: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, navigationResponse r: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }

    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) {
        if problem?.url != w.url?.absoluteString { problem = nil }
        reading = false; zapped = nil
        if browser.front === self { browser.stopTools() }
    }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) {
        // Pages that set no background expect white, as in every other browser.
        w.isOpaque = true
        w.backgroundColor = .white
        w.underPageBackgroundColor = nil
        grounded(w)
        w.pageZoom = CGFloat(browser.core.rule(for: host)["textZoom"] as? Double ?? 100) / 100
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        progress = 1
        guard BRCore.isWeb(url) else { return }
        browser.core.visited(url, title: title)
        browser.changed()
        findIcon()
        Task { try? await Task.sleep(for: .seconds(1.2)); if browser.front === self { await snap(keep: true) } }
    }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { progress = 1 }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        progress = 1
        let e = e as NSError
        // Given up for a newer address, or because it turned out to be a file.
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && e.code == 102) {
            if popup, w.url == nil { browser.close(self) } else if let u = w.url?.absoluteString, BRCore.isWeb(u) { url = u }
            return
        }
        let u = (e.userInfo[NSURLErrorFailingURLStringErrorKey] as? String) ?? going
        let http = upgraded[u] ?? ""
        switch e.code {
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorServerCertificateNotYetValid, NSURLErrorClientCertificateRejected, NSURLErrorClientCertificateRequired:
            // Someone who asked for the http address may still have it: that was never private.
            problem = Problem(kind: .certificate, url: u, detail: "", http: http)
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
            problem = Problem(kind: .failed, url: u, detail: "No site was found at this address, or you're offline.")
        case NSURLErrorNotConnectedToInternet:
            problem = Problem(kind: .failed, url: u, detail: "You're offline.")
        case _ where !http.isEmpty:
            problem = Problem(kind: .plain, url: u, detail: BRCore.host(of: u), http: http)
        case NSURLErrorTimedOut:
            problem = Problem(kind: .failed, url: u, detail: "The site took too long to answer.")
        case NSURLErrorHTTPTooManyRedirects:
            problem = Problem(kind: .failed, url: u, detail: "The site keeps sending the page in circles. It may need cookies: allow them for this site and reload.")
        default:
            problem = Problem(kind: .failed, url: u, detail: "The page couldn't be opened.")
        }
        url = u
        browser.changed()
    }
    func webView(_ w: WKWebView, didReceive c: URLAuthenticationChallenge, completionHandler done: @escaping @MainActor (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let m = c.protectionSpace.authenticationMethod
        guard m == NSURLAuthenticationMethodHTTPBasic || m == NSURLAuthenticationMethodHTTPDigest else {
            // Certificates are the system's to judge. There is no code here that says yes to a bad one.
            return done(.performDefaultHandling, nil)
        }
        guard browser.front === self, c.previousFailureCount < 3 else { return done(.cancelAuthenticationChallenge, nil) }
        browser.ask(Question(kind: .signIn, from: c.protectionSpace.host, text: c.protectionSpace.realm ?? "") { ok, name, secret in
            done(ok ? .useCredential : .cancelAuthenticationChallenge, ok ? URLCredential(user: name, password: secret, persistence: .forSession) : nil)
        })
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        let again = Date().timeIntervalSince(lastCrash) < 10
        lastCrash = Date()
        reading = false; zapped = nil
        if again { problem = Problem(kind: .failed, url: url, detail: "This page keeps crashing.") }
        else if browser.front === self { reload() } else { pending = url; shut() }
    }

    private func findIcon() {
        let h = host
        if let i = browser.pictures.load(h, "icon") { icon = i }
        run("(function(){var l=[].slice.call(document.querySelectorAll('link[rel~=\"icon\" i],link[rel=\"apple-touch-icon\" i]')).map(function(e){return e.href}).filter(function(u){return /^https:/.test(u)&&!/\\.svg/.test(u)});return l[l.length-1]||new URL('/favicon.ico',location.href).href})()") { [weak self] r in
            guard let self, let s = r as? String, let u = URL(string: s), u.scheme == "https" else { return }
            Task {
                guard let (d, _) = try? await Browser.quiet.data(from: u), d.count < 1 << 20, let i = UIImage(data: d), self.host == h else { return }
                self.icon = i
                self.browser.pictures.save(i, h, "icon")
            }
        }
    }
}

extension Page: WKUIDelegate {
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        guard browser.front === self else { return nil }
        let p = browser.make()
        p.popup = true
        p.opener = self
        let v = p.open(c)
        browser.select(p)
        return v
    }
    // A page may close itself only if a page opened it.
    func webViewDidClose(_ w: WKWebView) { if popup { browser.close(self) } }

    // Only the page you are looking at may put a question in front of you.
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping @MainActor () -> Void) {
        guard browser.front === self else { return done() }
        browser.ask(Question(kind: .alert, from: f.securityOrigin.host, text: m) { _, _, _ in done() })
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping @MainActor (Bool) -> Void) {
        guard browser.front === self else { return done(false) }
        browser.ask(Question(kind: .confirm, from: f.securityOrigin.host, text: m) { ok, _, _ in done(ok) })
    }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText d: String?, initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping @MainActor (String?) -> Void) {
        guard browser.front === self else { return done(nil) }
        browser.ask(Question(kind: .prompt, from: f.securityOrigin.host, text: m, start: d ?? "") { ok, t, _ in done(ok ? t : nil) })
    }
    // Camera, microphone, motion: no. Location needs a line in Info.plist to be asked for at all; there is none.
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler done: @escaping @MainActor (WKPermissionDecision) -> Void) { done(.deny) }
    func webView(_ w: WKWebView, requestDeviceOrientationAndMotionPermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, decisionHandler done: @escaping @MainActor (WKPermissionDecision) -> Void) { done(.deny) }

    func webView(_ w: WKWebView, contextMenuConfigurationForElement e: WKContextMenuElementInfo, completionHandler done: @escaping @MainActor (UIContextMenuConfiguration?) -> Void) {
        guard let u = e.linkURL?.absoluteString, BRCore.isWeb(u) else { return done(nil) }
        done(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let b = self?.browser else { return nil }
            return UIMenu(title: BRCore.pretty(u), children: [
                UIAction(title: "Open as a new page", image: UIImage(systemName: "plus.square")) { _ in b.openNew(u) },
                UIAction(title: "Open on the wall", image: UIImage(systemName: "square.grid.2x2")) { _ in b.openBehind(u) },
                UIAction(title: "Copy link", image: UIImage(systemName: "doc.on.doc")) { _ in UIPasteboard.general.string = u },
            ])
        })
    }
}

extension Page: WKDownloadDelegate {
    /// Nothing is written until the user says so.
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename s: String, completionHandler done: @escaping @MainActor (URL?) -> Void) {
        guard browser.asking == nil, let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return done(nil) }
        let clean = BRCore.cleanName(s) as NSString
        var to = dir.appendingPathComponent(clean as String)
        for i in 2..<1000 where FileManager.default.fileExists(atPath: to.path) {
            to = dir.appendingPathComponent(clean.deletingPathExtension + " (\(i))" + (clean.pathExtension.isEmpty ? "" : "." + clean.pathExtension))
        }
        let size = BRCore.sizeText(r.expectedContentLength)
        let from = BRCore.host(of: r.url?.absoluteString ?? "")
        browser.asking = Asking(title: to.lastPathComponent, note: size.isEmpty ? from : size + "  ·  " + from, yes: "Save", no: "Don't save") { [weak self] ok in
            if ok { self?.downloads[d] = to.lastPathComponent; self?.browser.say("Saving") }
            done(ok ? to : nil)
        }
    }
    func downloadDidFinish(_ d: WKDownload) { downloads[d] = nil; browser.say("Saved to Files, in brwsr") }
    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) {
        if let n = downloads.removeValue(forKey: d) { browser.say("Couldn't save \(n)") }
    }
}
