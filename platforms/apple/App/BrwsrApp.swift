import SwiftUI

@main
struct BrwsrApp: App {
    @State private var browser: Browser
    @Environment(\.scenePhase) private var phase

    init() {
        var dir = URL.applicationSupportDirectory.appendingPathComponent("brwsr")
        var defaults = UserDefaults.standard
        #if DEBUG
        // The tests start from nothing each time and never fetch lists.
        if ProcessInfo.processInfo.arguments.contains("-fresh") {
            dir = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defaults = UserDefaults(suiteName: "brwsr.fresh")!
            defaults.removePersistentDomain(forName: "brwsr.fresh")
        }
        #endif
        let b = Browser(directory: dir, defaults: defaults)
        _browser = State(initialValue: b)
        let test = ProcessInfo.processInfo.arguments.contains("-fresh")
        #if DEBUG
        // Unit tests run inside the app and bring their own browser: this one would fight it over WebKit's one store.
        if NSClassFromString("XCTestCase") != nil { return }
        #endif
        // brwsr is dark, whatever the page it is laid over.
        UITextField.appearance().keyboardAppearance = .dark
        Task { await b.start(fetch: !test) }
    }

    var body: some Scene {
        WindowGroup {
            Shell(browser: browser)
                .preferredColorScheme(browser.light ? .light : .dark)     // brwsr's own colours are the same in both
                .onOpenURL { browser.openNew($0.absoluteString) }
        }
        .onChange(of: phase) { _, p in if p == .background { browser.leave() } }
        .commands { Keys(browser: browser) }
    }
}

/// The keyboard on an iPad: the same keys as on a computer.
struct Keys: Commands {
    let browser: Browser
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Page") { browser.toWall(); browser.pill = .address("") }.keyboardShortcut("t")
            Button("Close Page") { if let p = browser.front { browser.close(p) } }.keyboardShortcut("w")
            Button("Reopen Page") { browser.reopen() }.keyboardShortcut("t", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .appSettings) { Button("Settings") { browser.pill = .settings }.keyboardShortcut(",") }
        CommandMenu("Page") {
            Button("Address") { browser.pill = .address(nil) }.keyboardShortcut("l")
            Button("Back") { browser.backward() }.keyboardShortcut("[")
            Button("Forward") { browser.front?.forward() }.keyboardShortcut("]")
            Button("Reload") { browser.front?.reload() }.keyboardShortcut("r")
            Button("All Pages") { if browser.onWall { if let c = browser.current { browser.select(c) } } else { browser.toWall() } }.keyboardShortcut(.upArrow, modifiers: .option)
            Button("Next Page") { browser.step(1) }.keyboardShortcut(.tab, modifiers: .control)
            Button("Previous Page") { browser.step(-1) }.keyboardShortcut(.tab, modifiers: [.control, .shift])
            Button("Bigger") { browser.size(1) }.keyboardShortcut("=")
            Button("Smaller") { browser.size(-1) }.keyboardShortcut("-")
            Button("Usual Size") { browser.size(0) }.keyboardShortcut("0")
            Button("Find on Page") { if browser.front != nil { browser.stopTools(); browser.finding = true } }.keyboardShortcut("f")
            Button("Read Mode") { if let p = browser.front { p.read(!p.reading) } }.keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Close What Is Open") { browser.escape() }.keyboardShortcut(.escape, modifiers: []).disabled(!browser.open)
            Button("Zap an Element") { browser.zap() }.keyboardShortcut("x", modifiers: [.command, .shift])
        }
    }
}
