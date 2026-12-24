import WebKit
import XCTest
@testable import brwsr

/// The real WebKit against platforms/qt/tests/site.py, which must be running on this Mac:
/// plain http on 18080, and a certificate nobody trusts on 18443.
@MainActor
final class BrowserTests: XCTestCase {
    private let site = "http://localhost:18080"
    private var browser: Browser!

    override func setUp() async throws {
        let d = UserDefaults(suiteName: "brwsr.tests")!
        d.removePersistentDomain(forName: "brwsr.tests")
        browser = Browser(directory: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString), defaults: d)
        await browser.start(fetch: false)
    }

    private func until(_ what: String, _ s: Double = 20, _ ok: () async -> Bool) async throws {
        let end = Date().addingTimeInterval(s)
        while Date() < end { if await ok() { return }; try await Task.sleep(for: .milliseconds(80)) }
        XCTFail("never: " + what)
        throw CancellationError()
    }
    private func open(_ path: String) async throws -> Page {
        browser.go(site + path, fresh: false)
        let p = try XCTUnwrap(browser.current)
        try await until("loaded " + path) { p.progress == 1 && p.web?.isLoading == false && p.url == self.site + path && !p.title.isEmpty }
        return p
    }
    private func inPage(_ p: Page, _ js: String) async -> Any? { try? await p.web?.evaluateJavaScript(js, in: nil, contentWorld: .page) }
    /// What the site was asked for so far. Read with a web view of its own: outside of one, iOS may refuse plain http.
    private func log() async throws -> [[String: Any]] {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        let w = WKWebView(frame: .zero, configuration: c)
        w.load(URLRequest(url: URL(string: site + "/log")!))
        var text = ""
        try await until("read the site's log") {
            guard !w.isLoading, w.url?.path() == "/log" else { return false }
            text = (try? await w.evaluateJavaScript("document.body.innerText")) as? String ?? ""
            return text.hasPrefix("[") && text.hasSuffix("]")
        }
        return try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [[String: Any]] ?? []
    }

    func testBuiltInListIsTakenByWebKit() {
        XCTAssertFalse(browser.lists.compiled.isEmpty)
        XCTAssertGreaterThan(browser.lists.ruleCount, 100)
    }

    /// Every rule made from the real lists must be one WebKit takes: it refuses a whole list over one bad rule.
    func testRealListsAreTakenByWebKit() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BRWSR_LISTS"] else { throw XCTSkip("no lists given") }
        let files = try FileManager.default.contentsOfDirectory(atPath: dir).map { dir + "/" + $0 }
        try XCTSkipIf(files.isEmpty, "no lists fetched")
        let start = Date()
        let made = BRFilters(fromFiles: files)
        print("brwsr: \(made.ruleCount) rules in \(made.ruleLists.count) lists, made in \(Date().timeIntervalSince(start)) s")
        for (i, json) in made.ruleLists.enumerated() {
            let t = Date()
            let l = try await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "real-\(i)", encodedContentRuleList: json)
            XCTAssertNotNil(l)
            print("brwsr: list \(i), \(json.utf8.count / 1_000_000) MB, compiled in \(Date().timeIntervalSince(t)) s")
        }
    }

    func testAdsNeverLeaveAndThePageSeesNothingOfOurs() async throws {
        let p = try await open("/")
        let ad = await inPage(p, "typeof adRan") as? String
        XCTAssertEqual(ad, "undefined")
        let seen = await inPage(p, "[typeof __brwsr, typeof BrwsrBridge, typeof __brwsrTop, String(navigator.globalPrivacyControl)].join()") as? String
        XCTAssertEqual(seen, "undefined,undefined,undefined,true")
        let ours = try await p.web?.evaluateJavaScript("typeof __brwsr", in: nil, contentWorld: Page.ours) as? String
        XCTAssertEqual(ours, "object")
        // A rule by path, on this very server: the request is never made.
        _ = await inPage(p, "var s=document.createElement('script');s.src='/adsbygoogle.js';s.onerror=function(){window.stopped=1};document.body.appendChild(s);0")
        try await until("ad request refused") { await self.inPage(p, "window.stopped") as? Int == 1 }
        let asked = try await log().contains { ($0["path"] as? String)?.contains("adsbygoogle") == true }
        XCTAssertFalse(asked)
    }

    func testCookiesAreRefusedUntilAllowed() async throws {
        await browser.setCookies(false, "localhost")
        let start = try await log().count
        var p = try await open("/two")
        var got = await inPage(p, "document.cookie") as? String
        XCTAssertEqual(got, "")
        p = try await open("/three")
        var sent = try await log().dropFirst(start).contains { $0["cookie"] is String && ($0["path"] as? String) != "/log" }
        XCTAssertFalse(sent, "a cookie went out")

        await browser.setCookies(true, "localhost")
        do {
            try await until("cookie kept once allowed") { (await self.inPage(p, "document.cookie") as? String ?? "").contains("fromserver=1") }
        } catch {
            let store = WKWebsiteDataStore.default().httpCookieStore
            let policy = await withCheckedContinuation { c in store.getCookiePolicy { c.resume(returning: $0.rawValue) } }
            let jar = await store.allCookies().map(\.name), seen = await inPage(p, "document.cookie") as? String ?? "nothing"
            let next = try await open("/five"), later = await inPage(next, "document.cookie") as? String ?? "nothing"
            XCTFail("the page sees \(seen), the jar holds \(jar), the policy is \(policy), the next page sees \(later)")
            throw error
        }
        let from = try await log().count
        p = try await open("/four")
        sent = try await log().dropFirst(from).contains { ($0["cookie"] as? String ?? "").contains("fromserver=1") }
        XCTAssertTrue(sent, "an allowed site gets its cookie back")

        await browser.setCookies(false, "localhost")
        try await until("reloaded without cookies") {
            guard p.web?.isLoading == false else { return false }
            return await self.inPage(p, "document.cookie") as? String == ""
        }
        got = await inPage(p, "document.cookie") as? String
        XCTAssertEqual(got, "")
    }

    func testNoWayPastABadCertificate() async throws {
        browser.go("https://localhost:18443/", fresh: true)
        let p = try XCTUnwrap(browser.current)
        try await until("certificate refused") { p.problem?.kind == .certificate }
        XCTAssertEqual(p.problem?.http, "")
    }

    func testLinksThatReachOut() async throws {
        let p = try await open("/three")
        for bad in ["javascript:document.title='x'", "file:///etc/passwd", "tel:123"] {
            _ = await inPage(p, "location.href=\(BRCore.quote(bad));0")
            try await Task.sleep(for: .milliseconds(250))
        }
        XCTAssertEqual(p.url, site + "/three")
        XCTAssertNil(browser.asking, "only a tap may ask to leave")
        let q = try await open("/popup")
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(browser.pages.count, 1, "no window without a tap")
        _ = q
    }

    func testZapsAndReadMode() async throws {
        let p = try await open("/")
        browser.ruled { $0.zap("#promo", on: "localhost") }
        try await until("zapped") { await self.inPage(p, "getComputedStyle(promo).display") as? String == "none" }
        p.reload()
        try await Task.sleep(for: .milliseconds(200))
        try await until("still zapped") {
            guard p.web?.isLoading == false else { return false }
            return await self.inPage(p, "getComputedStyle(promo).display") as? String == "none"
        }
        browser.ruled { $0.unzap(0, text: false, on: "localhost") }
        p.read(true)
        try await until("read mode") { p.reading }
        XCTAssertTrue(p.back())
        XCTAssertFalse(p.reading)
        let b = try await open("/banner")
        try await until("cookie banner refused") { await self.inPage(b, "window.said") as? String == "no" }
    }

    func testCameraAndPlaceAreDenied() async throws {
        let p = try await open("/six")
        _ = await inPage(p, "window.geo='';navigator.geolocation.getCurrentPosition(function(){geo='yes'},function(e){geo='no'});window.cam='no';if(navigator.mediaDevices)navigator.mediaDevices.getUserMedia({video:true}).then(function(){cam='yes'},function(){});0")
        try await until("place denied") { await self.inPage(p, "geo") as? String == "no" }
        let cam = await inPage(p, "cam") as? String
        XCTAssertEqual(cam, "no")
    }

    func testOpenPagesComeBack() async throws {
        _ = try await open("/two")
        XCTAssertEqual(browser.listed.count, 1)
        browser.openBehind(site + "/five")
        XCTAssertEqual(browser.listed.count, 2)
        browser.go("localhost:18080/two", fresh: true)
        XCTAssertEqual(browser.listed.count, 2, "an address that is open goes to that page")
    }
}
