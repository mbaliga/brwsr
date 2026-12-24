import SwiftUI

/// The only thing brwsr puts on a page. Tap: address and menu. Pull: left back, right forward, down
/// reload, up share. Hold, then drag: another corner. The distances are the Android app's own.
struct Orb: View {
    let browser: Browser
    let inset: CGFloat
    let size: CGSize
    @State private var shift = CGSize.zero
    @State private var pull = ""
    @State private var armed = false
    @State private var lifted = false
    @State private var held = false
    @State private var moved = false
    @State private var hold: Task<Void, Never>?

    private var page: Page? { browser.front }
    private var behind: Bool { page.map { $0.canGoBack || $0.reading || $0.problem != nil } ?? false }
    private func can(_ p: String) -> Bool { BRCore.pull(p, enabledOnPage: page != nil, canGoForward: page?.canGoForward ?? false) }
    private var home: CGPoint {
        CGPoint(x: browser.atRight ? size.width - inset - 27 : inset + 27, y: browser.atBottom ? size.height - inset - 27 : inset + 27)
    }
    private static let symbols = ["Back": "arrow.left", "Forward": "arrow.right", "Reload": "arrow.clockwise", "Share": "square.and.arrow.up", "Wall": "square.grid.2x2.fill"]
    private static let words = ["Back": "BACK", "Forward": "FORWARD", "Reload": "RELOAD", "Share": "SHARE", "Wall": "PAGES"]
    private static let ways: [(String, CGFloat, CGFloat, String)] = [("Left", -1, 0, "chevron.left"), ("Right", 1, 0, "chevron.right"), ("Up", 0, -1, "chevron.up"), ("Down", 0, 1, "chevron.down")]

    var body: some View {
        let act = armed ? BRCore.action(of: pull, canGoBack: behind) : ""
        ZStack {
            if held, !lifted, !armed, page != nil {
                ForEach(Self.ways, id: \.0) { w in
                    Image(systemName: w.3).font(.system(size: 13, weight: .bold))
                        .foregroundStyle(pull == w.0 && can(w.0) ? Ink.bright : .white.opacity(can(w.0) ? 0.45 : 0.12))
                        .shadow(color: .black.opacity(0.6), radius: 3)
                        .offset(x: w.1 * 53, y: w.2 * 53)
                }
            }
            face(act)
            if armed {
                Text(Self.words[act] ?? "").font(.system(size: 10, weight: .semibold, design: .monospaced)).kerning(1).foregroundStyle(Ink.bright)
                    .shadow(color: Ink.near, radius: 2).shadow(color: Ink.near, radius: 2)
                    .offset(y: pull == "Down" && !browser.atBottom ? 46 : -46)
            }
        }
        .frame(width: 54, height: 54).contentShape(Circle().inset(by: -8))
        .contentShape(.hoverEffect, Circle()).hoverEffect(.highlight)
        .background(ShareFrom(browser: browser, what: browser.sharing))
        .gesture(drag)
        .sensoryFeedback(.impact(weight: .light), trigger: armed)
        .sensoryFeedback(.impact(weight: .medium), trigger: lifted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Address and menu").accessibilityAddTraits(.isButton).accessibilityIdentifier("orb")
        .accessibilityAction { tap() }
        .accessibilityActions {
            if page != nil { ForEach(["Left", "Right", "Down", "Up"].filter(can), id: \.self) { p in Button((Self.words[BRCore.action(of: p, canGoBack: behind)] ?? "").capitalized) { browser.act(BRCore.action(of: p, canGoBack: behind)) } } }
        }
        .offset(shift).position(home)
    }

    private func face(_ act: String) -> some View {
        Circle().fill(LinearGradient(colors: [Ink.high, Ink.surface], startPoint: .top, endPoint: .bottom))
            .overlay(Circle().strokeBorder(page?.plain == true ? Ink.warning.opacity(0.7) : Ink.rim))
            .overlay {
                Circle().fill(armed ? Ink.bright : page != nil ? Color(hex: 0xE9E6E2) : .clear).frame(width: 34, height: 34)
                if armed { Image(systemName: Self.symbols[act] ?? "").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.near) }
                else if let p = page {
                    if let i = p.icon { Image(uiImage: i).resizable().scaledToFit().frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 4)) }
                    else { Text(BRCore.displayName(p.host).prefix(1)).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.near) }
                } else { Image(systemName: "magnifyingglass").font(.system(size: 19, weight: .medium)).foregroundStyle(Ink.text) }
            }
            .overlay {
                // The ring fills while the page loads.
                if let p = page, p.progress < 1, p.problem == nil {
                    Circle().inset(by: 1.3).trim(from: 0, to: p.progress).stroke(Ink.accent, style: StrokeStyle(lineWidth: 2.6, lineCap: .round)).rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.2), value: p.progress)
                }
            }
            .frame(width: 54, height: 54)
            .scaleEffect(lifted ? 1.14 : 1)
            .shadow(color: .black.opacity(0.4), radius: 9, y: 3)
            .animation(.snappy(duration: 0.15), value: lifted)
    }

    private func tap() { browser.pill = .address(nil) }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { g in
                if !held {
                    held = true; moved = false
                    hold = Task { try? await Task.sleep(for: .milliseconds(450)); if !Task.isCancelled, held, !moved { lifted = true } }
                }
                let x = g.translation.width, y = g.translation.height
                if lifted { shift = g.translation; return }
                if !moved, hypot(x, y) < 10 { return }
                moved = true
                let way = BRCore.pull(dx: x, dy: y), far = max(abs(x), abs(y)), ok = can(way)
                let off = BRCore.offset(for: far, enabled: ok)
                pull = way
                shift = way == "Left" ? CGSize(width: -off, height: 0) : way == "Right" ? CGSize(width: off, height: 0) : way == "Up" ? CGSize(width: 0, height: -off) : CGSize(width: 0, height: off)
                armed = ok && far >= BRCore.arm(at: way, corner: browser.settings.corner, inset: inset)
            }
            .onEnded { g in
                hold?.cancel()
                let fire = armed ? BRCore.action(of: pull, canGoBack: behind) : ""
                if lifted {
                    let was = CGPoint(x: home.x + shift.width, y: home.y + shift.height)
                    browser.settings.corner = BRCore.corner(nearX: was.x, y: was.y, width: size.width, height: size.height)
                    shift = CGSize(width: was.x - home.x, height: was.y - home.y)
                } else if !moved { tap() }
                held = false; lifted = false; armed = false; pull = ""
                withAnimation(.spring(duration: 0.36, bounce: 0.36)) { shift = .zero }
                if !fire.isEmpty { browser.act(fire) }
            }
    }
}
