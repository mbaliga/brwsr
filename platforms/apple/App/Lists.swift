import Foundation
import Observation
import WebKit

struct ListSpec {
    let id, title, url: String
    /// The Android app's lists, less the three that are only names of sites (AdGuard DNS, StevenBlack,
    /// URLhaus): WebKit compiles every rule on the phone, and those are three hundred thousand more.
    static let all = [
        ListSpec(id: "easylist", title: "EasyList", url: "https://easylist.to/easylist/easylist.txt"),
        ListSpec(id: "easyprivacy", title: "EasyPrivacy", url: "https://easylist.to/easylist/easyprivacy.txt"),
        ListSpec(id: "ublock", title: "uBlock filters", url: "https://ublockorigin.github.io/uAssets/filters/filters.txt"),
        ListSpec(id: "ublock-privacy", title: "uBlock Privacy", url: "https://ublockorigin.github.io/uAssets/filters/privacy.txt"),
        ListSpec(id: "pgl", title: "Peter Lowe's list", url: "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=hosts&showintro=0&mimetype=plaintext"),
        ListSpec(id: "fanboy-annoyance", title: "Fanboy Annoyances", url: "https://secure.fanboy.co.nz/fanboy-annoyance.txt"),
    ]
}

/// Fetches the lists and has WebKit compile them. The built-in list is ready before the first page;
/// the big ones replace it when they are.
@MainActor @Observable
final class Lists {
    private(set) var filters = BRFilters(fromFiles: [])
    private(set) var compiled: [WKContentRuleList] = []
    private(set) var ruleCount = 0
    private(set) var updating = false
    private(set) var note = "Built-in list only"
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let dir: URL
    @ObservationIgnored private let builtin: String
    private static let maxAge: TimeInterval = 4 * 24 * 3600

    init(dir: URL, builtin: String) {
        self.dir = dir
        self.builtin = builtin
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func file(_ s: ListSpec) -> URL { dir.appendingPathComponent(s.id + ".txt") }
    private func age(_ s: ListSpec) -> TimeInterval? {
        ((try? FileManager.default.attributesOfItem(atPath: file(s).path))?[.modificationDate] as? Date).map { -$0.timeIntervalSinceNow }
    }

    func start(fetch: Bool) async {
        await build([builtin])
        let have = ListSpec.all.filter { age($0) != nil }
        if !have.isEmpty { await build([builtin] + have.map { file($0).path }) }
        if fetch, ListSpec.all.contains(where: { (age($0) ?? .infinity) > Self.maxAge }) { await update() }
    }

    func update() async {
        guard !updating else { return }
        updating = true
        note = "Updating"
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: c)
        var failed: [String] = []
        for s in ListSpec.all {
            var r = URLRequest(url: URL(string: s.url)!)
            r.setValue("brwsr", forHTTPHeaderField: "User-Agent")
            do {
                let (data, answer) = try await session.data(for: r)
                let head = String(decoding: data.prefix(256), as: UTF8.self).lowercased()
                // An error page in a list's place would block nothing and look up to date.
                guard (answer as? HTTPURLResponse)?.statusCode == 200, data.count > 64, data.count < 32 << 20, !head.contains("<html") else { throw URLError(.badServerResponse) }
                try data.write(to: file(s), options: .atomic)
            } catch { failed.append(s.title) }
        }
        await build([builtin] + ListSpec.all.map { file($0).path }.filter { FileManager.default.fileExists(atPath: $0) })
        updating = false
        if failed.isEmpty { note = "Updated " + Date().formatted(date: .abbreviated, time: .omitted) } else { note = "Couldn't fetch " + failed.joined(separator: ", ") }
    }

    private func build(_ paths: [String]) async {
        let made = await Task.detached(priority: .utility) { BRFilters(fromFiles: paths) }.value
        var out: [WKContentRuleList] = []
        guard let store = WKContentRuleListStore.default() else { return }
        for (i, json) in made.ruleLists.enumerated() {
            do { if let l = try await store.compileContentRuleList(forIdentifier: "brwsr-\(i)", encodedContentRuleList: json) { out.append(l) } }
            catch { print("brwsr: WebKit refused rule list \(i): \(error)") }
        }
        // Never swap a working blocker for one WebKit wouldn't take.
        guard !out.isEmpty else { return }
        filters = made
        compiled = out
        ruleCount = made.ruleCount
        if let oldest = ListSpec.all.compactMap(age).max() { note = "Updated " + Date(timeIntervalSinceNow: -oldest).formatted(date: .abbreviated, time: .omitted) }
        changed()
    }
}
