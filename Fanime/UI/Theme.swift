import SwiftUI

// The colours of the web page (../fanime-web/index.html), which has one theme only: dark.
extension Color {
    static let back = Color(hex: 0x100F12)
    static let surface = Color(hex: 0x18171C)
    static let raised = Color(hex: 0x222028)
    static let line = Color(hex: 0x2C2935)
    static let ink = Color(hex: 0xF3F2F7)
    static let muted = Color(hex: 0x9893A5)
    static let brand = Color(hex: 0x0AA86D)
    static let good = Color(hex: 0x86EFAC)
    static let busy = Color(hex: 0x93C5FD)
    static let waiting = Color(hex: 0xFCD34D)
    static let bad = Color(hex: 0xFCA5A5)

    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// A Lucide icon (tools/make_icons.py).
struct Icon: View {
    let name: String
    let size: CGFloat

    init(_ name: String, size: CGFloat = 20) {
        self.name = name
        self.size = size
    }

    var body: some View { Image(name).resizable().frame(width: size, height: size).accessibilityHidden(true) }
}

struct IconButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Icon(icon).foregroundStyle(Color.ink).frame(width: 40, height: 44).contentShape(.rect) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/// The look of a button with words.
struct Pill: View {
    let text: String
    var back = Color.brand

    var body: some View {
        Text(verbatim: text).font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(.white)
            .padding(.horizontal, 16).frame(minHeight: 40).background(back, in: .capsule).contentShape(.capsule)
    }
}

/// A small word with a coloured back.
struct Badge: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(verbatim: text).font(.caption2.weight(.semibold)).foregroundStyle(tint).lineLimit(2)
            .padding(.horizontal, 8).padding(.vertical, 3).background(tint.opacity(0.15), in: .rect(cornerRadius: 10))
    }
}

struct Loader: View {
    var body: some View { ProgressView().controlSize(.large).tint(.brand).frame(maxWidth: .infinity, maxHeight: .infinity) }
}

/// A line in the middle of an empty page.
struct Note: View {
    let text: String

    var body: some View { Text(verbatim: text).font(.subheadline).foregroundStyle(Color.muted).multilineTextAlignment(.center).frame(maxWidth: 340).padding(24).frame(maxWidth: .infinity) }
}

/// A cover with the title on it.
struct Card: View {
    let title: String
    let line: String
    let badge: String?
    let cover: URL?

    var body: some View {
        Cover(url: cover).aspectRatio(2 / 3, contentMode: .fit)
            .overlay { LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: Color(hex: 0x0A090D).opacity(0.35), location: 0.55), .init(color: Color(hex: 0x0A090D).opacity(0.94), location: 1)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title).font(.footnote.weight(.bold)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading)
                    if !line.isEmpty { Text(verbatim: line).font(.caption2).foregroundStyle(Color.muted).lineLimit(1) }
                }
                .padding(10)
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(verbatim: badge).font(.caption2.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.back.opacity(0.85), in: .capsule).overlay { Capsule().strokeBorder(Color.brand) }.padding(8)
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.line) }
            .contentShape(.rect(cornerRadius: 12))
            .accessibilityElement(children: .combine)
    }
}

/// Two covers in a row on a phone, more where there is room.
struct CardGrid<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158, maximum: 230), spacing: 12)], spacing: 12) { content }.padding(12)
    }
}

/// List, Today, Week.
struct TabRow: View {
    static let names = ["List", "Today", "Week"]
    @Binding var tab: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Self.names.enumerated()), id: \.offset) { index, name in
                Button { withAnimation { tab = index } } label: {
                    Text(verbatim: name).font(.footnote.weight(.semibold)).foregroundStyle(index == tab ? .white : Color.muted)
                        .frame(maxWidth: .infinity, minHeight: 36).background(index == tab ? Color.brand : .clear, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(index == tab ? .isSelected : [])
            }
        }
        .padding(4).background(Color.surface, in: .capsule).overlay { Capsule().strokeBorder(Color.line) }
        .padding(.horizontal, 12).padding(.vertical, 6)
    }
}

/// How much of the server's disk is free. A tap says it in words.
struct DiskBadge: View {
    let disk: Disk?
    let onTap: (String) -> Void

    var body: some View {
        let free = disk?.freePercent ?? 100
        Button { if let disk { onTap(disk.words) } } label: {
            Text(verbatim: disk.map { "\($0.freePercent)%" } ?? "--%").font(.caption.weight(.bold)).foregroundStyle(free < 10 ? Color.bad : free < 30 ? .waiting : .ink)
                .padding(.horizontal, 11).frame(height: 28).overlay { Capsule().strokeBorder(free < 10 ? Color(hex: 0xEF4444) : free < 30 ? Color(hex: 0xF59E0B) : .brand, lineWidth: 1.5) }
                .frame(height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(disk?.words ?? "Disk space")
    }
}

/// The box to search in, with its button.
struct SearchBox: View {
    let hint: String
    @Binding var text: String
    let onSearch: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(hint, text: $text).font(.subheadline).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search).focused($focused).onSubmit(go)
            if !text.isEmpty {
                Button { text = ""; focused = true } label: { Icon("x", size: 17).foregroundStyle(Color.muted).frame(width: 34, height: 40).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Clear the search")
            }
            Button(action: go) { Icon("search", size: 17).foregroundStyle(.white).frame(width: 46, height: 36).background(Color.brand, in: .capsule).contentShape(.capsule) }.buttonStyle(.plain).accessibilityLabel("Search")
        }
        .padding(.leading, 16).padding(4).background(Color.surface, in: .capsule).overlay { Capsule().strokeBorder(focused ? Color.brand : .line) }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .onAppear { if text.isEmpty { focused = true } }
    }

    private func go() {
        focused = false
        onSearch()
    }
}

/// Nothing answers at the address.
struct Lost: View {
    let onAddress: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Icon("server", size: 28).foregroundStyle(Color.brand).frame(width: 60, height: 60).background(Color.surface, in: .rect(cornerRadius: 18)).padding(.bottom, 10)
            Text(verbatim: "Can't reach the server").font(.headline)
            Text(verbatim: "Nothing answers at \(Server.address.components(separatedBy: "://").last!). The phone has to be on the same network, and fanime has to be switched on in Settings › Privacy & Security › Local Network.")
                .font(.subheadline).foregroundStyle(Color.muted).multilineTextAlignment(.center).frame(maxWidth: 330)
            Button(action: onAddress) { Pill(text: "Change address") }.buttonStyle(.plain).padding(.top, 14)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    /// A message that goes away by itself.
    func toast(_ message: Binding<String?>) -> some View { modifier(Toast(message: message)) }

    /// The dark back and small title bar every page has.
    func page(_ title: String) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.back).foregroundStyle(Color.ink)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbarBackground(Color.back, for: .navigationBar)
    }
}

private struct Toast: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message {
                    Text(verbatim: message).font(.subheadline.weight(.medium)).foregroundStyle(Color.ink).multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 11)
                        .background(Color.raised, in: .rect(cornerRadius: 22)).overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.line) }
                        .padding(24).transition(.opacity).allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.2), value: message)
            .task(id: message) {
                guard let message else { return }
                UIAccessibility.post(notification: .announcement, argument: message)
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { self.message = nil }
            }
    }
}
