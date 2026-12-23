import SwiftUI
import WebKit

/// The strip a question or a tool sits on: the page fades into the dark behind it.
struct Strip<V: View>: View {
    let atBottom: Bool
    let safe: EdgeInsets
    @ViewBuilder let content: V
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(atBottom ? .top : .bottom, 54).padding(atBottom ? .bottom : .top, max(16, atBottom ? safe.bottom : safe.top) + 4)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Ink.near.opacity(0.95), location: 0.36), .init(color: Ink.near, location: 1)], startPoint: atBottom ? .top : .bottom, endPoint: atBottom ? .bottom : .top))
            .frame(maxHeight: .infinity, alignment: atBottom ? .bottom : .top)
    }
}

struct AskBar: View {
    let asking: Asking
    let atBottom: Bool
    let safe: EdgeInsets
    let answer: (Bool) -> Void
    var body: some View {
        Strip(atBottom: atBottom, safe: safe) {
            Text(asking.title).font(.system(size: 18)).foregroundStyle(Ink.text).lineLimit(2).truncationMode(.middle)
            Text(asking.note).font(.system(size: 13)).foregroundStyle(Ink.dim).lineLimit(1)
            HStack(spacing: 6) { Chip(text: asking.yes, accent: true) { answer(true) }; Chip(text: asking.no) { answer(false) }.keyboardShortcut(.cancelAction) }
        }
    }
}

/// A question from the page itself. It always says which site is asking.
struct QuestionView: View {
    let question: Question
    let answer: (Bool, String, String) -> Void
    @State private var line = ""
    @State private var secret = ""
    var body: some View {
        let sign = question.kind == .signIn
        VStack(alignment: .leading, spacing: 16) {
            Text(sign ? "\(question.from) wants a name and password" : "\(question.from) says").font(.system(size: 13, design: .monospaced)).foregroundStyle(Ink.dim)
            if !question.text.isEmpty { Text(question.text).font(.system(size: 18)).lineSpacing(3).foregroundStyle(Ink.text).lineLimit(14) }
            if sign || question.kind == .prompt { field(TextField("", text: $line)) }
            if sign { field(SecureField("", text: $secret)) }
            HStack(spacing: 6) {
                Chip(text: sign ? "Sign in" : "OK", accent: true) { answer(true, line, secret) }
                if question.kind != .alert { Chip(text: "Cancel") { answer(false, "", "") }.keyboardShortcut(.cancelAction) }
            }
        }
        .frame(maxWidth: 420, alignment: .leading).padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.near.opacity(0.8))
        .onAppear { line = question.start }
    }
    private func field(_ f: some View) -> some View {
        f.textInputAutocapitalization(.never).autocorrectionDisabled().foregroundStyle(Ink.text).tint(Ink.accent)
            .padding(.horizontal, 18).frame(height: 48).background(Capsule().fill(Ink.groove))
    }
}

/// The controls for zapping. The page does the pointing (zappr.js); this says what to do with it.
struct ZapBar: View {
    let browser: Browser
    let page: Page
    let safe: EdgeInsets
    @State private var searching = false
    @State private var query = ""
    @State private var count = -1
    @State private var byText = false
    @State private var up = 0
    @FocusState private var typing: Bool

    private func call(_ f: String, _ then: ((Any?) -> Void)? = nil) { page.run("window.__brwsrZappr&&__brwsrZappr." + f, then) }
    private func json(_ r: Any?) -> [String: Any] { ((r as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }) as? [String: Any] ?? [:] }
    private func search() {
        call("search(\(BRCore.quote(query)),\(up))") { r in let o = json(r); count = o["count"] as? Int ?? -1; byText = o["mode"] as? String == "text" }
    }
    private func zap(_ alike: Bool) {
        let h = page.host
        call("zap(\(alike))") { r in if let s = r as? String { browser.ruled { $0.zap(s, on: h) } }; page.zapped = nil }
    }
    private func zapFound() {
        let h = page.host
        call("zapSearch()") { r in
            let o = json(r)
            if let s = o["selector"] as? String { browser.ruled { $0.zap(s, on: h) } }
            else if let t = o["text"] as? String { browser.ruled { $0.zapText(t, up: o["up"] as? Int ?? 0, on: h) } }
            query = ""; count = -1
        }
    }

    var body: some View {
        Strip(atBottom: browser.atBottom, safe: safe) {
            if searching {
                TextField("", text: $query, prompt: Text(".selector, or words on the page").foregroundStyle(Ink.faint))
                    .font(.system(size: 15, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled().foregroundStyle(Ink.text).tint(Ink.accent).focused($typing)
                    .onKeyPress(.escape) { browser.stopTools(); return .handled }
                    .padding(.horizontal, 18).frame(height: 46).background(Capsule().fill(Ink.groove))
                    .task(id: query) { if (try? await Task.sleep(for: .milliseconds(250))) != nil { search() } }
                row {
                    Chip(text: count > 0 ? "Zap all \(count)" : "Zap all", accent: true, enabled: count > 0, action: zapFound)
                    if byText { Chip(text: "Wider") { up += 1; search() } }
                    if byText, up > 0 { Chip(text: "Narrower") { up -= 1; search() } }
                    Chip(text: "Point instead") { searching = false; query = ""; call("search('',0)") }
                    Chip(text: "Done") { browser.stopTools() }.keyboardShortcut(.cancelAction)
                }
            } else {
                Text(page.zapped?.desc ?? "Tap anything on the page").font(.system(size: 14, design: page.zapped == nil ? .default : .monospaced)).foregroundStyle(page.zapped == nil ? Ink.dim : Ink.text).lineLimit(1)
                row {
                    let on = page.zapped != nil
                    Chip(text: "Zap", accent: true, enabled: on) { zap(false) }
                    if let n = page.zapped?.alike, n > 1 { Chip(text: "All \(n) alike") { zap(true) } }
                    Chip(text: "Wider", enabled: on) { call("parent()") }
                    Chip(text: "Narrower", enabled: on) { call("child()") }
                    Chip(text: "Search") { searching = true; typing = true }
                    Chip(text: "Done") { browser.stopTools() }.keyboardShortcut(.cancelAction)
                }
            }
        }
    }
    private func row<V: View>(@ViewBuilder _ v: () -> V) -> some View { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 4) { v() } } }
}

struct FindBar: View {
    let browser: Browser
    let page: Page
    let safe: EdgeInsets
    @State private var words = ""
    @State private var missing = false
    @FocusState private var typing: Bool
    private func look(_ back: Bool) {
        let c = WKFindConfiguration()
        c.backwards = back; c.caseSensitive = false; c.wraps = true
        Task { let r = try? await page.web?.find(words, configuration: c); missing = !words.isEmpty && r?.matchFound != true }
    }
    var body: some View {
        Strip(atBottom: browser.atBottom, safe: safe) {
            TextField("", text: $words, prompt: Text("Find on page").foregroundStyle(Ink.faint))
                .textInputAutocapitalization(.never).autocorrectionDisabled().foregroundStyle(missing ? Ink.warning : Ink.text).tint(Ink.accent).focused($typing).submitLabel(.search)
                .onKeyPress(.escape) { browser.stopTools(); return .handled }
                .padding(.horizontal, 18).frame(height: 46).background(Capsule().fill(Ink.groove))
                .onSubmit { look(false) }.onChange(of: words) { _, _ in look(false) }
            HStack(spacing: 4) {
                Chip(text: "Next") { look(false) }
                Chip(text: "Previous") { look(true) }
                Chip(text: "Done") { browser.stopTools() }.keyboardShortcut(.cancelAction)
            }
        }
        .onAppear { typing = true }
    }
}
