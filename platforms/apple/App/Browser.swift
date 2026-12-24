import Observation
import SwiftUI
import UIKit
import WebKit

/// Something the page wants to know. [answer] gets yes or no, and up to two lines of text.
struct Question {
    enum Kind { case alert, confirm, prompt, signIn }
    let kind: Kind
    let from: String
    let text: String
    var start = ""
    let answer: (Bool, String, String) -> Void
}

/// A yes-or-no of ours: save this file, open that app.
struct Asking {
    let title, note, yes, no: String
    let answer: (Bool) -> Void
}

/// Small pictures of sites, on this device only.
final class Pictures {
    private let dir: URL
    init(_ dir: URL) {
        self.dir = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    private func file(_ host: String, _ kind: String) -> URL {
        dir.appendingPathComponent(host.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" ? String($0) : "_" }.joined() + "." + kind)
    }
    func save(_ i: UIImage, _ host: String, _ kind: String) {
        guard !host.isEmpty else { return }
        let to = file(host, kind)
        DispatchQueue.global(qos: .utility).async { try? (kind == "icon" ? i.pngData() : i.jpegData(compressionQuality: 0.72))?.write(to: to, options: .atomic) }
    }
    func load(_ host: String, _ kind: String) -> UIImage? { host.isEmpty ? nil : UIImage(contentsOfFile: file(host, kind).path) }
    func clear() { for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) } }
}

@MainActor @Observable
final class Browser {
    let settings: Settings
    let lists: Lists
    @ObservationIgnored let core: BRCore
    @ObservationIgnored let pictures: Pictures

    var pages: [Page] = []
    var current: Page?
    var onWall = true
    var zapping = false
    var finding = false
    var toast = ""
    var asking: Asking?
    /// A page that asks stands still until it is answered. Anything that reads the screen aloud would wait for it, so it
    /// is only shown the question.
    var question: Question? { didSet { for p in pages { p.web?.accessibilityElementsHidden = question != nil } } }
    var sharing: String?
    var pill: PillMode?
    /// Bumped when something in the core that a view shows has changed.
    var beat = 0
    @ObservationIgnored var plainOk: Set<String> = []
    @ObservationIgnored private(set) var cookieRules: WKContentRuleList?
    @ObservationIgnored private var shutPages: [String] = []
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private let dir: URL
    /// Asks for nothing but what it is told to: no cookies, no cache.
    static let quiet: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.urlCache = nil
        c.timeoutIntervalForRequest = 8
        return URLSession(configuration: c)
    }()

    /// The page being looked at; nil on the wall.
    var front: Page? { onWall ? nil : current }
    var listed: [Page] { pages.filter { !$0.url.isEmpty } }

    init(directory: URL, defaults: UserDefaults) {
        dir = directory
        settings = Settings(defaults)
        let bundle = Bundle.main.resourcePath ?? ""
        core = BRCore(directory: directory.path, scripts: bundle)
        pictures = Pictures(directory.appendingPathComponent("pictures"))
        lists = Lists(dir: directory.appendingPathComponent("filters"), builtin: bundle + "/builtin.txt")
        core.searchEngine = settings.search
        core.adblock = settings.adblock
        core.refuseCookies = settings.refuseCookies
        lists.changed = { [weak self] in
            guard let self else { return }
            core.filters = lists.filters
            rearm()
        }
        let last = (try? JSONDecoder().decode([String].self, from: Data(contentsOf: directory.appendingPathComponent("open.json")))) ?? []
        for u in last where BRCore.isWeb(u) { let p = make(); p.url = u; p.pending = u; p.title = core.title(of: u) }
    }

    func start(fetch: Bool = true) async {
        await compileCookieRules()
        followCookies()
        await sweep()
        await lists.start(fetch: fetch)
    }

    // MARK: pages

    func make() -> Page { let p = Page(self); pages.append(p); return p }

    func select(_ p: Page) {
        stopTools()
        if let was = front, was !== p { Task { await was.snap() } }
        current = p
        onWall = false
        p.wake()
        followCookies()
    }
    func toWall() {
        guard !onWall else { return }
        stopTools()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if let p = current {
            if p.url.isEmpty { close(p) } else { Task { await p.snap(keep: true) } }
        }
        onWall = true
        beat += 1
    }
    func close(_ p: Page) {
        guard let i = pages.firstIndex(where: { $0 === p }) else { return }
        if !p.url.isEmpty { shutPages = Array((shutPages + [p.url]).suffix(20)) }
        pages.remove(at: i)
        if current === p {
            current = nil
            if !onWall { if let o = p.opener, pages.contains(where: { $0 === o }) { select(o) } else { stopTools(); onWall = true } }
        }
        p.shut()
        changed()
    }
    func reopen() { if let u = shutPages.popLast() { openNew(u) } }
    private func opened(_ url: String) -> Page? { let k = BRCore.key(of: url); return listed.first { BRCore.key(of: $0.url) == k } }

    /// What was typed: an open page if it is one, else a load. From the wall that is always a page of its own.
    func go(_ text: String, fresh: Bool) {
        let u = core.resolve(text)
        guard !u.isEmpty else { return }
        if let hit = opened(u) { if hit === front { hit.reload() } else { select(hit) }; return }
        let p = fresh ? make() : front ?? make()
        select(p)
        p.load(u)
    }
    func openNew(_ text: String) {
        let u = core.fromOutside(text)
        guard !u.isEmpty else { return }
        if let hit = opened(u) { select(hit); return }
        let p = make(); select(p); p.load(u)
    }
    func openBehind(_ u: String) { let p = make(); p.url = u; p.pending = u; changed(); say("On the wall") }
    func step(_ n: Int) {
        let l = listed
        guard !l.isEmpty else { return }
        let i = l.firstIndex { $0 === current } ?? 0
        select(l[((i + (onWall ? 0 : n)) % l.count + l.count) % l.count])
    }
    func backward() {
        if onWall { if let c = current { select(c) } } else if current?.back() != true { toWall() }
    }
    func act(_ a: String) {
        switch a {
        case "Back", "Wall": backward()
        case "Forward": current?.forward()
        case "Reload": current?.reload()
        case "Share": sharing = current?.url
        default: break
        }
    }

    /// Open pages are saved as they change, so nothing is lost if the system ends the app.
    func changed() {
        beat += 1
        let u = listed.map(\.url)
        let to = dir.appendingPathComponent("open.json")
        try? JSONEncoder().encode(u).write(to: to, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func leave() { core.save(); changed(); Task { await sweep() } }

    /// The keyboard's bigger, smaller and usual: the page's own size, or how many to a row on the wall.
    func size(_ n: Int) {
        guard let p = front else {
            withAnimation(.snappy(duration: 0.28)) { settings.cols = n == 0 ? settings.usualCols : settings.cols - n }
            return
        }
        let z = n == 0 ? 100 : min(300, max(50, (core.rule(for: p.host)["textZoom"] as? Double ?? 100) + Double(n * 10)))
        ruled { $0.setRule("textZoom", to: z, for: p.host) }
        p.web?.pageZoom = CGFloat(z) / 100
        say("\(Int(z))%")
    }

    /// Esc closes what is on top, and says no to a question.
    func escape() {
        if let q = question { question = nil; q.answer(false, "", "") }
        else if let a = asking { asking = nil; a.answer(false) }
        else if pill != nil { pill = nil }
        else { stopTools() }
    }
    /// A light page right up to the clock: then the clock is dark.
    var light: Bool {
        guard !onWall, pill == nil, question == nil, let p = current, p.problem == nil, p.light else { return false }
        return atBottom || !(zapping || finding || asking != nil)       // with the orb at the top, their dark strip is there
    }

    // MARK: tools

    func zap() {
        guard let p = front, p.web != nil else { return }
        if p.reading { p.read(false) }
        p.zapped = nil
        p.run(core.zapprScript(token: p.token))
        zapping = true
    }
    func stopTools() {
        if zapping { current?.run("window.__brwsrZappr&&__brwsrZappr.stop()") }
        zapping = false
        finding = false
    }
    func say(_ t: String) {
        toast = t
        toastTask?.cancel()
        toastTask = Task { try? await Task.sleep(for: .seconds(2)); if !Task.isCancelled { toast = "" } }
    }
    func ask(_ q: Question) {
        // A second question while one is up is answered "no" rather than piled on top.
        if question != nil { q.answer(false, "", "") } else { question = q }
    }
    func askOutside(_ u: String, from host: String) {
        guard asking == nil else { return }
        asking = Asking(title: u, note: "\(host) wants to open this with another app", yes: "Open", no: "No") { [weak self] ok in
            guard ok, BRCore.classify(u, tapped: true) == 1, let url = URL(string: u) else { return }
            UIApplication.shared.open(url, options: [:]) { done in if !done { self?.say("Nothing on this device opens that link") } }
        }
    }

    // MARK: rules

    func rearm() { for p in pages { p.arm(live: p === current) } }
    /// Any change to one site or to all: into the open pages now, and saved.
    func ruled(_ change: (BRCore) -> Void) { change(core); beat += 1; core.save(); rearm() }

    private func compileCookieRules() async {
        cookieRules = try? await WKContentRuleListStore.default()?.compileContentRuleList(forIdentifier: "brwsr-cookies", encodedContentRuleList: core.cookieRuleList)
    }
    func setCookies(_ allow: Bool, _ host: String) async {
        core.setCookies(allow, for: host)
        core.save()
        beat += 1
        rearm()
        await withCheckedContinuation { c in followCookies { c.resume() } }
        if !allow { await forget { !$0.isEmpty && BRCore.key(of: host).hasSuffix($0) } }
        current?.reload()
    }
    func setRefuseCookies(_ on: Bool) async {
        settings.refuseCookies = on
        core.refuseCookies = on
        rearm()
        followCookies()
        if on { await sweep() }
    }
    /// WebKit has one cookie switch for the app, so it follows the page in front, as on Android. Pages
    /// behind it are covered by the rule list, which keeps cookies off their requests.
    /// [then] runs once the switch has been thrown: a page asked for sooner might be asked for the old way.
    func followCookies(as host: String? = nil, then: @escaping @MainActor () -> Void = {}) {
        let h = host ?? front?.host ?? ""
        WKWebsiteDataStore.default().httpCookieStore.setCookiePolicy(core.cookiesAllowed(h) ? .allow : .disallow) { then() }
    }
    /// Throws away whatever sites that aren't allowed have stored.
    func sweep() async {
        guard settings.refuseCookies else { return }
        let c = core
        await forget { !c.cookiesAllowed($0) }
    }
    private func forget(_ which: (String) -> Bool) async {
        let store = WKWebsiteDataStore.default(), types = WKWebsiteDataStore.allWebsiteDataTypes()
        let gone = await store.dataRecords(ofTypes: types).filter { which($0.displayName) }
        if !gone.isEmpty { await store.removeData(ofTypes: types, for: gone) }
    }
    func clearData() async {
        core.forgetHistory()
        core.save()
        pictures.clear()
        for p in pages { p.picture = nil; p.icon = nil }
        shutPages = []
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        beat += 1
        say("Cleared")
    }
}
