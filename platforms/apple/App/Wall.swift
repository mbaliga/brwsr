import SwiftUI
import UIKit

/// Where brwsr opens, and what it has instead of tabs: every open page, edge to edge, each with its
/// address on a gradient at its foot. Pinch for more or fewer to a row.
struct Wall: View {
    let browser: Browser
    let safe: EdgeInsets
    let size: CGSize
    @State private var startCols: Int?

    var body: some View {
        let _ = browser.beat
        let pages = browser.listed
        let n = browser.settings.cols
        let w = size.width / CGFloat(n)
        let dense = w < 90
        // On a wide screen a few pages grow taller, to fill it.
        let count = pages.isEmpty ? browser.core.topSites.count : pages.count, rows = max(1, (count + n - 1) / n)
        let least = w / BRCore.tileAspect(width: size.width, height: size.height)
        let whole = (size.height - safe.top) / CGFloat(rows)
        let h = browser.settings.wide && whole > least * 0.9 ? min(whole, w * 1.5) : least
        ScrollView(showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 0), count: n), spacing: 0) {
                if pages.isEmpty {
                    ForEach(browser.core.topSites, id: \.host) { s in
                        Tile(host: s.host, address: s.host, name: s.title, picture: browser.pictures.load(s.host, "page"), dense: dense, size: CGSize(width: w, height: h), close: nil) {
                            let p = browser.make(); browser.select(p); p.load(s.url)
                        }
                        .contextMenu {
                            Button(s.pinned ? "Unpin" : "Pin", systemImage: s.pinned ? "pin.slash" : "pin") { browser.core.pin(s.url, title: s.title, on: !s.pinned); browser.core.save(); browser.beat += 1 }
                            Button("Remove", systemImage: "xmark") { browser.core.hideSite(s.host); browser.core.save(); browser.beat += 1 }
                        }
                    }
                } else {
                    ForEach(pages) { p in
                        Tile(host: p.host, address: BRCore.pretty(p.url), name: p.name, picture: p.picture ?? browser.pictures.load(p.host, "page"), dense: dense, size: CGSize(width: w, height: h),
                             close: { withAnimation(.snappy(duration: 0.26)) { browser.close(p) } }) { browser.select(p) }
                    }
                }
            }
        }
        .contentMargins(.top, safe.top, for: .scrollContent)
        .background(Ink.near)
        .background(Pinch { z in
            guard let z, browser.pill == nil else { startCols = nil; return }
            let from = startCols ?? browser.settings.cols
            if startCols == nil { startCols = from }
            let to = BRCore.cols(from: from, zoom: z)
            if to != browser.settings.cols { withAnimation(.snappy(duration: 0.28)) { browser.settings.cols = to } }
        })
        .sensoryFeedback(.selection, trigger: n)
        .accessibilityIdentifier("wall")
    }
}

/// Two fingers on the wall: how far apart they are against where they began, and nil when they lift.
/// SwiftUI's own pinch loses to the scrolling and the tiles under it; this one is heard alongside them.
private struct Pinch: UIViewRepresentable {
    let scale: (CGFloat?) -> Void

    final class Spot: UIView, UIGestureRecognizerDelegate {
        var scale: (CGFloat?) -> Void = { _ in }
        private var pinch: UIPinchGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let pinch { pinch.view?.removeGestureRecognizer(pinch) }
            pinch = nil
            guard let window else { return }
            let p = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
            p.delegate = self
            window.addGestureRecognizer(p)
            pinch = p
        }
        @objc private func pinched(_ p: UIPinchGestureRecognizer) {
            switch p.state {
            case .began, .changed: scale(p.scale)
            default: scale(nil)
            }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeUIView(context: Context) -> Spot {
        let s = Spot()
        s.isUserInteractionEnabled = false
        s.scale = scale
        return s
    }
    func updateUIView(_ s: Spot, context: Context) { s.scale = scale }
}

private struct Tile: View {
    let host, address, name: String
    let picture: UIImage?
    let dense: Bool
    let size: CGSize
    let close: (() -> Void)?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            ZStack(alignment: .bottom) {
                if let picture {
                    // Cut at its foot: the top of a page is what you know it by.
                    Color.clear.overlay(alignment: .top) { Image(uiImage: picture).resizable().aspectRatio(contentMode: .fill).frame(width: size.width).frame(minHeight: size.height, alignment: .top) }
                } else {
                    let hue = Double(host.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 360 }) / 360
                    LinearGradient(colors: [Color(hue: hue, saturation: 0.38, brightness: 0.34), Color(hue: hue, saturation: 0.5, brightness: 0.13)], startPoint: .top, endPoint: .bottom)
                    Text(name.prefix(1).uppercased()).font(.system(size: max(18, min(80, size.width * 0.26)), weight: .light)).foregroundStyle(.white.opacity(0.88)).frame(maxHeight: .infinity)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.9)], startPoint: .top, endPoint: .bottom).frame(height: dense ? 30 : 58)
                Text(address).font(.system(size: dense ? 9 : 12, weight: .medium, design: .monospaced)).foregroundStyle(Ink.text).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(dense ? 5 : 11)
            }
            .frame(width: size.width, height: size.height).clipped().contentShape(Rectangle())
        }
        .buttonStyle(.plain).contentShape(.hoverEffect, Rectangle()).hoverEffect(.highlight)
        .accessibilityLabel(name + ", " + address)
        .overlay(alignment: .topTrailing) {
            if let close {
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Ink.text)
                        .frame(width: 26, height: 26).background(Circle().fill(Ink.surface.opacity(0.8)))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).contentShape(.hoverEffect, Circle().inset(by: 9)).hoverEffect(.highlight).accessibilityLabel("Close \(name)")
            }
        }
    }
}
