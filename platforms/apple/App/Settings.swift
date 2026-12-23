import Foundation
import Observation

/// App-wide preferences, written through to UserDefaults.
@Observable
final class Settings {
    private let store: UserDefaults
    var corner: String { didSet { store.set(corner, forKey: "corner") } }
    var inset: Double { didSet { store.set(inset, forKey: "inset") } }
    private var few: Int { didSet { store.set(few, forKey: "cols") } }
    private var many: Int { didSet { store.set(many, forKey: "colsWide") } }
    /// Set by the shell: a window with room for more pages to a row, which has a number of its own.
    var wide = false
    /// How many pages to a row on the wall.
    var cols: Int {
        get { wide ? many : few }
        set { let n = min(6, max(1, newValue)); if wide { many = n } else { few = n } }
    }
    var usualCols: Int { wide ? 4 : 2 }
    var search: String { didSet { store.set(search, forKey: "search") } }
    var suggestions: Bool { didSet { store.set(suggestions, forKey: "suggestions") } }
    var adblock: Bool { didSet { store.set(adblock, forKey: "adblock") } }
    var refuseCookies: Bool { didSet { store.set(refuseCookies, forKey: "refuseCookies") } }

    init(_ store: UserDefaults) {
        self.store = store
        store.register(defaults: ["corner": "BottomRight", "inset": 44.0, "cols": 2, "colsWide": 4, "search": "DuckDuckGo", "suggestions": true, "adblock": true, "refuseCookies": true])
        corner = store.string(forKey: "corner") ?? "BottomRight"
        inset = min(96, max(24, store.double(forKey: "inset")))
        few = min(6, max(1, store.integer(forKey: "cols")))
        many = min(6, max(1, store.integer(forKey: "colsWide")))
        search = store.string(forKey: "search") ?? "DuckDuckGo"
        suggestions = store.bool(forKey: "suggestions")
        adblock = store.bool(forKey: "adblock")
        refuseCookies = store.bool(forKey: "refuseCookies")
    }
}
