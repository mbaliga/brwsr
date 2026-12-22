import Foundation
import Observation

/// App-wide preferences, written through to UserDefaults.
@Observable
final class Settings {
    private let store: UserDefaults
    var corner: String { didSet { store.set(corner, forKey: "corner") } }
    var inset: Double { didSet { store.set(inset, forKey: "inset") } }
    var cols: Int { didSet { store.set(cols, forKey: "cols") } }
    var search: String { didSet { store.set(search, forKey: "search") } }
    var suggestions: Bool { didSet { store.set(suggestions, forKey: "suggestions") } }
    var adblock: Bool { didSet { store.set(adblock, forKey: "adblock") } }
    var refuseCookies: Bool { didSet { store.set(refuseCookies, forKey: "refuseCookies") } }

    init(_ store: UserDefaults) {
        self.store = store
        store.register(defaults: ["corner": "BottomRight", "inset": 44.0, "cols": 2, "search": "DuckDuckGo", "suggestions": true, "adblock": true, "refuseCookies": true])
        corner = store.string(forKey: "corner") ?? "BottomRight"
        inset = min(96, max(24, store.double(forKey: "inset")))
        cols = min(6, max(1, store.integer(forKey: "cols")))
        search = store.string(forKey: "search") ?? "DuckDuckGo"
        suggestions = store.bool(forKey: "suggestions")
        adblock = store.bool(forKey: "adblock")
        refuseCookies = store.bool(forKey: "refuseCookies")
    }
}
