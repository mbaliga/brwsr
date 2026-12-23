import SwiftUI

/// brwsr's palette, as on Android: near-black materials, warm ink, one violet accent.
enum Ink {
    static let near = Color(hex: 0x0A0809)
    static let surface = Color(hex: 0x16161A)
    static let high = Color(hex: 0x2C2C34)
    static let groove = Color(hex: 0x050506)
    static let edge = Color(hex: 0x3A3A44)
    static let rim = Color.white.opacity(0.16)
    static let text = Color(hex: 0xECE8E4).opacity(0.92)
    static let dim = Color(hex: 0xECE8E4).opacity(0.54)
    static let faint = Color(hex: 0xECE8E4).opacity(0.27)
    static let accent = Color(hex: 0x8E7BFF)
    static let bright = Color(hex: 0xA593FF)
    static let warning = Color(hex: 0xE0941A)
    static let danger = Color(hex: 0xE5564B)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 54
    var filled = false
    var bare = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.33, weight: .medium))
                .foregroundStyle(filled ? Ink.near : bare ? Ink.dim : Ink.text)
                .frame(width: size, height: size)
                .background(Circle().fill(filled ? Ink.bright : bare ? .clear : Ink.surface))
                .overlay(Circle().strokeBorder(filled || bare ? .clear : Ink.rim))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).contentShape(.hoverEffect, Circle()).hoverEffect(.highlight).accessibilityLabel(label)
    }
}

/// A choice in words. Only the one that matters is filled.
struct Chip: View {
    let text: String
    var accent = false
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.system(size: 15, weight: .medium)).lineLimit(1)
                .foregroundStyle(!enabled ? Ink.faint : accent ? Ink.near : Ink.text)
                .padding(.horizontal, accent ? 18 : 10).frame(height: 42)
                .background(Capsule().fill(accent && enabled ? Ink.accent : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).contentShape(.hoverEffect, Capsule()).hoverEffect(.highlight, isEnabled: enabled).disabled(!enabled)
    }
}

/// One line of a menu: words, a quieter note, at most a switch. No boxes, no rules between them.
struct Line: View {
    let text: String
    var note = ""
    var on: Bool?
    var more = false
    var color = Ink.text
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.system(size: 17)).foregroundStyle(color)
                    if !note.isEmpty { Text(note).font(.system(size: 13)).foregroundStyle(Ink.dim).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
                if let on {
                    Capsule().fill(on ? Ink.accent : Ink.high).frame(width: 44, height: 26)
                        .overlay(alignment: on ? .trailing : .leading) { Circle().fill(on ? Ink.near : Ink.dim).frame(width: 18).padding(4) }
                        .animation(.snappy(duration: 0.18), value: on)
                }
                if more { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.dim) }
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain).contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 14).inset(by: -10)).hoverEffect(.highlight)
        .accessibilityElement(children: .combine)
        .accessibilityValue(on.map { $0 ? "On" : "Off" } ?? "")
    }
}

/// One of several, as words in a row; the chosen one is lit.
struct Choices: View {
    let options: [(id: String, label: String)]
    let current: String
    let pick: (String) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(options, id: \.id) { o in
                    Button { pick(o.id) } label: {
                        Text(o.label).font(.system(size: 15)).foregroundStyle(o.id == current ? Ink.text : Ink.dim)
                            .padding(.horizontal, 13).frame(height: 36)
                            .background(Capsule().fill(o.id == current ? Ink.high : .clear))
                            .frame(height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).contentShape(.hoverEffect, Capsule().inset(by: 4)).hoverEffect(.highlight).accessibilityAddTraits(o.id == current ? .isSelected : [])
                }
            }
        }
        .padding(.leading, -13)
    }
}
