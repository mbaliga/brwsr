import SwiftUI

enum PillMode: Equatable { case address(String?), menu, site, settings }

extension Browser {
    var atBottom: Bool { settings.corner.hasPrefix("Bottom") }
    var atRight: Bool { settings.corner.hasSuffix("Right") }
}

/// The orb, opened: the address, what it could mean, and the menu. It rises from the orb's own edge
/// out of the dark, with no box around it.
struct Pill: View {
    @Bindable var browser: Browser
    let inset: CGFloat
    let safe: EdgeInsets
    let size: CGSize
    @State private var text = ""
    @State private var edited = false
    @State private var first = ""
    @State private var asked: [String] = []
    @State private var chosen: String?
    @FocusState private var typing: Bool

    private var page: Page? { browser.front }
    private var isAddress: Bool { if case .address = browser.pill { true } else { false } }
    private var found: [BRItem] {
        guard edited else { return [] }
        let l = browser.listed
        return browser.core.find(text, urls: l.map(\.url), titles: l.map(\.title))
    }
    private func close() { typing = false; browser.pill = nil }

    var body: some View {
        let bottom = browser.atBottom
        // On a wide screen the bar opens on the orb's side of it, not in the middle.
        let bar = min(size.width - 32, 720)
        let side = min(CGFloat(browser.settings.inset), max(16, (size.width - bar) / 2))
        ZStack(alignment: bottom ? .bottom : .top) {
            // Dark where there are words to read; the page shows only at the far edge, and not behind a menu.
            LinearGradient(stops: [.init(color: Ink.near.opacity(isAddress ? 0.5 : 0.95), location: 0), .init(color: Ink.near.opacity(0.95), location: 0.34), .init(color: Ink.near.opacity(0.99), location: 1)],
                           startPoint: bottom ? .top : .bottom, endPoint: bottom ? .bottom : .top)
                .contentShape(Rectangle()).onTapGesture(perform: close).accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            Key(name: "Close", key: .escape, action: close)
            VStack(spacing: 14) {
                if bottom { above; if showsBar { row } } else { if showsBar { row }; above }
            }
            .frame(width: bar)
            .padding(browser.atRight ? .trailing : .leading, side)
            .padding(bottom ? .bottom : .top, max(inset - 8, (bottom ? safe.bottom : safe.top) + 12))
            .frame(maxWidth: .infinity, alignment: browser.atRight ? .trailing : .leading)
        }
        .onAppear(perform: begin)
        .onChange(of: browser.pill) { _, _ in begin() }
        .task(id: text) {
            asked = []
            chosen = nil
            guard edited, browser.settings.suggestions else { return }
            let to = browser.core.suggestAddress(text)
            guard let u = URL(string: to), (try? await Task.sleep(for: .milliseconds(180))) != nil else { return }
            var r = URLRequest(url: u, timeoutInterval: 3)
            // A plain, common value: ours would single brwsr out.
            r.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
            guard let (d, a) = try? await Browser.quiet.data(for: r), !Task.isCancelled, (a as? HTTPURLResponse)?.statusCode == 200 else { return }
            asked = BRCore.readSuggestions(String(decoding: d.prefix(64 * 1024), as: UTF8.self), typed: text)
        }
    }

    private var showsBar: Bool { isAddress || browser.pill == .menu }
    private func begin() {
        guard case .address(let t) = browser.pill else { typing = false; return }
        text = t ?? page.map { BRCore.pretty($0.url) } ?? ""
        first = text
        edited = false
        typing = true
        // Asked for while it is still appearing, the keyboard now and then doesn't come.
        Task { try? await Task.sleep(for: .milliseconds(300)); if isAddress, !typing { typing = true } }
    }

    private var row: some View {
        let field = HStack(spacing: 4) {
            TextField("", text: $text, prompt: Text("Search or address").foregroundStyle(Ink.faint))
                .focused($typing).submitLabel(.go).keyboardType(.webSearch)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .foregroundStyle(Ink.text).tint(Ink.accent).font(.system(size: 17))
                .accessibilityIdentifier("address")
                .onSubmit { if let r = rows.first(where: { $0.id == chosen }) { take(r) } else { go() } }
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.escape) { close(); return .handled }
                .onChange(of: text) { _, t in if t != first { edited = true } }
                .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { n in
                    guard let f = n.object as? UITextField else { return }
                    f.selectAll(nil)
                    if f.keyboardAppearance != .dark { f.keyboardAppearance = .dark; f.reloadInputViews() }     // also over a light page
                }
                .onChange(of: typing) { _, on in if on, browser.pill == .menu { browser.pill = .address(nil) } }
            if !text.isEmpty, isAddress { RoundButton(symbol: "xmark", label: "Clear", size: 34, bare: true) { text = ""; edited = true; typing = true } }
        }
        .padding(.leading, 20).padding(.trailing, 8).frame(height: 54)
        .background(Capsule().fill(Ink.surface)).overlay(Capsule().strokeBorder(Ink.rim))
        let menu = RoundButton(symbol: browser.pill == .menu ? "xmark" : "ellipsis", label: browser.pill == .menu ? "Close menu" : "Menu") { if browser.pill == .menu { close() } else { browser.pill = .menu } }
        let send = RoundButton(symbol: "arrow.right", label: "Go", filled: true, action: go)
        return HStack(spacing: 8) {
            if browser.atRight { menu; field; if isAddress { send } } else { if isAddress { send }; field; menu }
        }
    }
    private func go() { let t = text, fresh = page == nil; close(); browser.go(t, fresh: fresh) }

    @ViewBuilder private var above: some View {
        switch browser.pill {
        case .address: results
        case .menu: menuList.frame(maxWidth: 440).frame(maxWidth: .infinity, alignment: browser.atRight ? .trailing : .leading)
        case .site: if let p = page { sheet { SiteSettings(browser: browser, page: p) } }
        case .settings: sheet { AppSettings(browser: browser) }
        case nil: EmptyView()
        }
    }
    private func sheet<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        ScrollView(showsIndicators: false) { v().padding(.horizontal, 14).padding(.vertical, 8) }
            .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(browser.atBottom ? .bottom : .top)
            .frame(maxWidth: 480, maxHeight: size.height - safe.top - safe.bottom - 40).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: browser.atRight ? .trailing : .leading)
    }

    /// Up and down through what was found, on a keyboard. It starts at the bar.
    private func move(_ by: Int) -> KeyPress.Result {
        let all = rows
        guard !all.isEmpty else { return .ignored }
        let to = (all.firstIndex { $0.id == chosen } ?? (browser.atBottom ? all.count : -1)) + by
        chosen = all.indices.contains(to) ? all[to].id : nil
        return .handled
    }
    private func take(_ r: Row) {
        let fresh = page == nil
        close()
        browser.go(r.go.isEmpty ? r.title : r.go, fresh: fresh)
    }

    private struct Row: Identifiable { let id, title, note, symbol: String; let open: Bool; let go: String }
    /// Nearest the bar is the best match.
    private var rows: [Row] {
        let local = found.map { Row(id: "u" + $0.url, title: $0.title.isEmpty ? BRCore.pretty($0.url) : $0.title, note: BRCore.pretty($0.url), symbol: $0.open ? "square.grid.2x2.fill" : "clock", open: $0.open, go: $0.url) }
        let web = asked.prefix(max(0, 9 - local.count)).map { Row(id: "w" + $0, title: $0, note: "", symbol: "magnifyingglass", open: false, go: "") }
        return browser.atBottom ? (local + web).reversed() : local + web
    }
    @ViewBuilder private var results: some View {
        let all = rows
        VStack(alignment: .leading, spacing: 0) {
            ForEach(all) { r in
                Button { take(r) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: r.symbol).font(.system(size: 13)).foregroundStyle(r.open ? Ink.bright : Ink.dim).frame(width: 18)
                        Text(r.title).font(.system(size: 16)).foregroundStyle(Ink.text).lineLimit(1)
                        if !r.note.isEmpty, r.note != r.title { Text(r.note).font(.system(size: 12, design: .monospaced)).foregroundStyle(Ink.dim).lineLimit(1).layoutPriority(-1) }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 46).contentShape(Rectangle())
                    .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(r.id == chosen ? 0.12 : 0)).padding(.horizontal, -12))
                }
                .buttonStyle(.plain).contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 14).inset(by: -12)).hoverEffect(.highlight)
                .accessibilityAddTraits(r.id == chosen ? .isSelected : [])
            }
            if all.isEmpty, !edited, page?.plain == true {
                Text("Not secure: this page came over plain http").font(.system(size: 13)).foregroundStyle(Ink.warning)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 68)      // over the address
            }
        }
        .padding(.horizontal, 14)
    }

    private var menuList: some View {
        VStack(spacing: 0) {
            if let p = page, p.problem == nil {
                Line(text: p.reading ? "Leave read mode" : "Read mode") { close(); p.read(!p.reading) }
                Line(text: "Zap an element") { close(); browser.zap() }
                Line(text: "Find on page") { close(); browser.finding = true }
            }
            if let p = page {
                let pinned = browser.core.isPinned(p.host)
                Line(text: pinned ? "Unpin from the first wall" : "Pin to the first wall") { browser.core.pin(p.url, title: p.title, on: !pinned); browser.core.save(); close() }
                Line(text: "This site", note: p.host, more: true) { browser.pill = .site }
                Line(text: "All pages") { close(); browser.toWall() }
            }
            Line(text: "Settings", more: true) { browser.pill = .settings }
        }
        .padding(.horizontal, 14)
    }
}

private struct Head: View {
    let text: String
    let back: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            RoundButton(symbol: "arrow.left", label: "Back", size: 44, bare: true, action: back).padding(.leading, -14)
            Text(text).font(.system(size: 21, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1).truncationMode(.middle)
            Spacer()
        }
        .frame(height: 60)
    }
}

struct SiteSettings: View {
    let browser: Browser
    let page: Page
    var body: some View {
        let _ = browser.beat
        let host = page.host, r = browser.core.rule(for: host)
        let is_ = { (k: String) in r[k] as? Bool ?? false }
        let set = { (k: String, v: Any) in browser.ruled { $0.setRule(k, to: v, for: host) } }
        let zoom = r["textZoom"] as? Double ?? 100
        VStack(alignment: .leading, spacing: 0) {
            Head(text: host) { browser.pill = .menu }
            if browser.settings.refuseCookies {
                let ok = browser.core.cookiesAllowed(host)
                Line(text: "Allow cookies", note: ok ? "This site can remember you" : "Refused. Turn on to sign in here", on: ok) { Task { await browser.setCookies(!ok, host) } }
            }
            Line(text: "Block ads and trackers", on: browser.settings.adblock && !is_("adblockOff")) { set("adblockOff", !is_("adblockOff")); page.reload() }
            Line(text: "JavaScript", on: !is_("jsOff")) { set("jsOff", !is_("jsOff")); page.reload() }
            HStack(spacing: 0) {
                Text("Size").font(.system(size: 17)).foregroundStyle(Ink.text)
                Spacer()
                Chip(text: "−") { size(zoom - 10) }
                Text("\(Int(zoom))%").font(.system(size: 15)).foregroundStyle(Ink.dim).frame(width: 54)
                Chip(text: "+") { size(zoom + 10) }
            }
            .frame(height: 48).padding(.top, 14)
            Line(text: "Dark", on: is_("dark")) { set("dark", !is_("dark")) }
            Line(text: "Unstick headers", on: is_("unstick")) { let was = is_("unstick"); set("unstick", !was); if was { page.reload() } }
            Line(text: "Hide images", on: is_("hideImages")) { set("hideImages", !is_("hideImages")) }
            Line(text: "Nakd", note: is_("nakd") ? "Stripped of its styling" : "", on: is_("nakd")) { let was = is_("nakd"); set("nakd", !was); if was { page.reload() } }
            Choices(options: [("Site", "Site's font"), ("Sans", "Sans"), ("Serif", "Serif"), ("Mono", "Mono")], current: r["font"] as? String ?? "Site") { set("font", $0) }.padding(.vertical, 8)
            let zaps = r["zaps"] as? [String] ?? []
            let words = (r["textZaps"] as? [[String: Any]] ?? []).map { $0["t"] as? String ?? "" }
            ForEach(Array(zaps.enumerated()), id: \.offset) { i, z in zapped(z, i, false, host) }
            ForEach(Array(words.enumerated()), id: \.offset) { i, z in zapped("“\(z)”", i, true, host) }
            Line(text: "Forget all of this", color: Ink.dim) { browser.ruled { $0.resetRule(for: host) }; Task { await browser.setCookies(false, host) } }
        }
    }
    private func size(_ z: Double) {
        browser.ruled { $0.setRule("textZoom", to: min(300, max(50, z)), for: page.host) }
        page.web?.pageZoom = CGFloat(browser.core.rule(for: page.host)["textZoom"] as? Double ?? 100) / 100
    }
    private func zapped(_ t: String, _ i: Int, _ isText: Bool, _ host: String) -> some View {
        HStack {
            Text(t).font(.system(size: 13, design: .monospaced)).foregroundStyle(Ink.dim).lineLimit(1).truncationMode(.middle)
            Spacer()
            Chip(text: "Bring back") { browser.ruled { $0.unzap(i, text: isText, on: host) }; page.reload() }
        }
    }
}

struct AppSettings: View {
    @Bindable var browser: Browser
    @State private var sure = false
    var body: some View {
        let s = browser.settings
        VStack(alignment: .leading, spacing: 0) {
            Head(text: "Settings") { browser.pill = .menu }
            Choices(options: BRCore.searchEngines.map { ($0, $0) }, current: s.search) { s.search = $0; browser.core.searchEngine = $0 }
            Line(text: "Search suggestions", note: "Words go to \(s.search) as you type. Addresses never do", on: s.suggestions) { s.suggestions.toggle() }
            Line(text: "Refuse cookies", note: s.refuseCookies ? "Until you allow a site" : "Every site may set its own", on: s.refuseCookies) { Task { await browser.setRefuseCookies(!s.refuseCookies) } }.padding(.top, 14)
            Line(text: "Block ads and trackers", note: "\(browser.lists.ruleCount.formatted()) rules  ·  \(browser.lists.note)", on: s.adblock) { s.adblock.toggle(); browser.core.adblock = s.adblock; browser.rearm() }
            Line(text: "Update the lists", color: browser.lists.updating ? Ink.dim : Ink.text) { Task { await browser.lists.update() } }
            HStack {
                Text("Orb from the edge").font(.system(size: 17)).foregroundStyle(Ink.text)
                Spacer()
                Slider(value: Binding(get: { s.inset }, set: { s.inset = $0 }), in: 24...96, step: 4).tint(Ink.accent).frame(width: 150)
            }
            .frame(height: 48).padding(.top, 14)
            Line(text: sure ? "Clear history, pictures and cookies?" : "Clear browsing data", note: sure ? "Tap again. Your choices for each site stay" : "", color: sure ? Ink.danger : Ink.text) {
                if sure { browser.pill = nil; Task { await browser.clearData() } } else { sure = true }
            }
            .padding(.top, 14)
            Text("brwsr " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")).font(.system(size: 13)).foregroundStyle(Ink.faint).padding(.top, 22)
        }
    }
}
