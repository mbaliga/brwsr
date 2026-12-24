import SwiftUI
import WebKit

/// What is on screen, back to front: the page, the wall, the orb, and whatever was asked for.
struct Shell: View {
    @Bindable var browser: Browser

    var body: some View {
        GeometryReader { g in
            let full = CGSize(width: g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom)
            let above = Self.buttons(g)
            let safe = EdgeInsets(top: g.safeAreaInsets.top + above, leading: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, trailing: g.safeAreaInsets.trailing)
            // One distance to both edges, never so small that the orb sits on the home bar.
            let inset = max(browser.settings.inset, g.safeAreaInsets.bottom + 10)
            ZStack {
                Ink.near
                Key(name: "Bigger", key: "+", with: .command) { browser.size(1) }     // the menu has the same key without shift
                if let p = browser.current {
                    Window(page: p, top: above > 0 ? safe.top : 0).opacity(browser.onWall ? 0.001 : 1).allowsHitTesting(!browser.onWall)
                    if !browser.onWall, let problem = p.problem { ProblemView(page: p, problem: problem) }
                }
                if browser.onWall { Wall(browser: browser, safe: safe, size: full).transition(.opacity) }
                if browser.pill == nil, !browser.zapping, !browser.finding, browser.asking == nil, browser.question == nil {
                    Orb(browser: browser, inset: inset, size: full).transition(.opacity)
                }
                if browser.zapping, let p = browser.front { ZapBar(browser: browser, page: p, safe: safe) }
                if browser.finding, let p = browser.front { FindBar(browser: browser, page: p, safe: safe) }
                if browser.pill != nil { Pill(browser: browser, inset: inset, safe: safe, size: full).transition(.opacity) }
                if let a = browser.asking { AskBar(asking: a, atBottom: browser.atBottom, safe: safe) { ok in browser.asking = nil; a.answer(ok) } }
                if let q = browser.question { QuestionView(question: q) { ok, a, b in browser.question = nil; q.answer(ok, a, b) } }
                // Fields take the keyboard, and Esc with it. Everything else that opens needs someone to hear it.
                if esc { Esc { browser.escape() }.frame(width: 0, height: 0) }
                if !browser.toast.isEmpty {
                    Text(browser.toast).font(.system(size: 15)).foregroundStyle(Ink.text)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .background(Capsule().fill(Ink.surface))
                        .frame(maxHeight: .infinity, alignment: browser.atBottom ? .bottom : .top).padding(.vertical, 60)
                        .transition(.opacity).allowsHitTesting(false)
                }
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
            // Only the page, on a page. But a window keeps the buttons it is moved and closed with.
            .persistentSystemOverlays(browser.onWall || above > 0 ? .automatic : .hidden)
            // A phone on its side is wide too, but has no height to go with it.
            .onChange(of: full.width >= 700 && full.height >= 500, initial: true) { _, wide in browser.settings.wide = wide }
            .animation(.easeOut(duration: 0.17), value: browser.onWall)
            .animation(.easeOut(duration: 0.16), value: browser.pill)
            .animation(.easeOut(duration: 0.18), value: browser.toast)
        }
        .ignoresSafeArea(.keyboard, edges: browser.pill == nil && !browser.zapping && !browser.finding && browser.question == nil ? .all : [])
        .background(Ink.near)
    }

    private var esc: Bool {
        if case .address = browser.pill { return false }
        return browser.pill != nil || browser.zapping || browser.asking != nil || browser.question.map { $0.kind == .alert || $0.kind == .confirm } == true
    }

    /// How far down the buttons reach that iPadOS puts in the corner of a window.
    private static func buttons(_ g: GeometryProxy) -> CGFloat {
        guard #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .pad else { return 0 }
        return g.containerCornerInsets.topLeading.height
    }
}

/// The system's share sheet. It lies behind the orb, so that on an iPad the sheet comes out of it.
struct ShareFrom: UIViewRepresentable {
    let browser: Browser
    let what: String?
    func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: UIView, context: Context) {
        guard let what else { return }
        DispatchQueue.main.async {      // not while SwiftUI is still drawing
            guard browser.sharing != nil else { return }
            browser.sharing = nil
            guard let u = URL(string: what), let root = v.window?.rootViewController, root.presentedViewController == nil else { return }
            let sheet = UIActivityViewController(activityItems: [u], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = v
            sheet.popoverPresentationController?.sourceRect = v.bounds
            root.present(sheet, animated: true)
        }
    }
}

/// A key for something that is on screen in another form, or closes it.
struct Key: View {
    let name: String
    let key: KeyEquivalent
    var with: EventModifiers = []
    let action: () -> Void
    var body: some View { Button(name, action: action).keyboardShortcut(key, modifiers: with).opacity(0).accessibilityHidden(true) }
}

/// Holds the keyboard while it is there, for Esc.
struct Esc: UIViewRepresentable {
    let action: () -> Void

    final class Ear: UIView {
        var action: () -> Void = {}
        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() } }
        }
        override var keyCommands: [UIKeyCommand]? {
            let k = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(pressed))
            k.wantsPriorityOverSystemBehavior = true
            return [k]
        }
        @objc private func pressed() { action() }
    }

    func makeUIView(context: Context) -> Ear { Ear() }
    func updateUIView(_ v: Ear, context: Context) { v.action = action }
}

/// Shows whichever page is in front; the others keep their web view but leave the screen.
struct Window: UIViewRepresentable {
    let page: Page
    /// Kept free above the page, in its own colour, for the window's buttons.
    let top: CGFloat

    final class Holder: UIView {
        var top: CGFloat = 0 { didSet { if top != oldValue { setNeedsLayout() } } }
        override func layoutSubviews() {
            super.layoutSubviews()
            subviews.first?.frame = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
        }
    }

    func makeUIView(context: Context) -> Holder { Holder() }
    func updateUIView(_ v: Holder, context: Context) {
        v.top = top
        v.backgroundColor = page.ground
        let w = page.pending.isEmpty ? page.web : nil
        // Read here so this runs again when the page gets its web view.
        _ = page.url; _ = page.progress
        guard v.subviews.first !== w else { return }
        v.subviews.forEach { $0.removeFromSuperview() }
        guard let w else { return }
        w.frame = v.bounds
        v.addSubview(w)
        v.setNeedsLayout()
    }
}

struct ProblemView: View {
    let page: Page
    let problem: Problem
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(problem.kind == .certificate ? "This may not be the real site" : problem.kind == .plain ? "No secure connection" : "Nothing here")
                .font(.system(size: 26, weight: .semibold)).foregroundStyle(Ink.text)
            Text(BRCore.pretty(problem.url)).font(.system(size: 13, design: .monospaced)).foregroundStyle(Ink.dim).lineLimit(2)
            Text(problem.kind == .certificate ? "Its certificate can't be trusted. brwsr didn't open it."
                : problem.kind == .plain ? "\(problem.detail) doesn't answer over https. Without it, anyone on the network can read or change this page." : problem.detail)
                .font(.system(size: 16)).lineSpacing(4).foregroundStyle(Ink.text)
            HStack(spacing: 6) {
                Chip(text: "Try again", accent: true) { page.reload() }
                if !problem.http.isEmpty { Chip(text: "Open without https") { page.openPlain() } }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: 420, alignment: .leading).padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.near)
    }
}
