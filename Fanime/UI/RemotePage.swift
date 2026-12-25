import SwiftUI

/// The buttons for the web page this phone is connected to.
struct RemotePage: View {
    let remote: Remote
    @State private var dragged: Double?
    @State private var turned: Double?
    @Environment(\.scenePhase) private var phase

    private var state: RemoteState { remote.state }
    private var on: Bool { state.id > 0 }

    var body: some View {
        GeometryReader { place in
            ScrollView {
                VStack(spacing: 0) {
                    if on { Cover(url: remote.api.picture(state.cover)).frame(width: 170, height: 245).clipShape(.rect(cornerRadius: 14)).padding(.bottom, 16).accessibilityHidden(true) }
                    Text(verbatim: on ? state.title ?? "" : "Connected").font(.headline).lineLimit(2)
                    Text(verbatim: on ? "Episode \(state.ep ?? 0)" : "Choose a downloaded episode in this app.\nIt plays on the web page.").font(.footnote).foregroundStyle(Color.muted).padding(.top, 4)
                    if let note { Text(verbatim: note).font(.footnote).foregroundStyle(Color.waiting).padding(.top, 8) }
                    if on { player }
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22).padding(.vertical, 20)
                .frame(maxWidth: 480).frame(maxWidth: .infinity, minHeight: place.size.height)
            }
        }
        .page("Remote")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Disconnect") { remote.leave() } } }
        .task(id: phase == .active) { if phase == .active { await remote.listen() } }
    }

    private var note: String? {
        if remote.lost { return "Can't reach the server. Trying again..." }
        guard let online = remote.online else { return "Connecting..." }
        if !online { return "The web page is closed or does not answer." }
        if state.blocked == true { return "Click once on the web page to let it play." }
        return state.failed == true ? "This episode could not be played." : nil
    }

    private var player: some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in position }.padding(.top, 18)
            HStack(spacing: 10) {
                round("10 seconds back", 52, .jump(-10)) { Text(verbatim: "-10").font(.subheadline.weight(.bold)) }
                round("Previous episode", 52, .prev) { Icon("skip-back", size: 22) }.disabled(state.prev != true).opacity(state.prev == true ? 1 : 0.35)
                round(state.playing == true ? "Pause" : "Play", 72, .toggle, back: .brand) { Icon(state.playing == true ? "pause" : "play", size: 30) }
                round("Next episode", 52, .next) { Icon("skip-forward", size: 22) }.disabled(state.next != true).opacity(state.next == true ? 1 : 0.35)
                round("10 seconds on", 52, .jump(10)) { Text(verbatim: "+10").font(.subheadline.weight(.bold)) }
            }
            // keeps its place when there is nothing to skip, so the buttons around it do not move
            let skip = state.skip ?? ""
            pill("Skip \(skip)", .skip).opacity(skip.isEmpty ? 0 : 1).disabled(skip.isEmpty).accessibilityHidden(skip.isEmpty)
            HStack(spacing: 4) {
                Button { send(.mute) } label: { Icon(state.muted == true ? "volume-x" : "volume-2", size: 22).frame(width: 44, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel(state.muted == true ? "Unmute" : "Mute")
                Slider(value: Binding { turned ?? (state.muted == true ? 0 : state.volume ?? 1) } set: { turned = $0 }, in: 0...1) { editing in
                    if !editing, let to = turned {
                        send(.volume(to))
                        turned = nil
                    }
                }
                .tint(.brand).accessibilityLabel("Volume")
            }
            HStack(spacing: 10) {
                pill(rateLabel(Float(state.rate ?? 1)), .rate).accessibilityLabel("Playback speed").accessibilityValue(rateLabel(Float(state.rate ?? 1)))
                pill(state.full == true ? "Exit full screen" : "Full screen", .full)
                pill("Stop", .close)
            }
        }
    }

    private var position: some View {
        let length = state.length ?? 0, now = dragged ?? remote.position
        return VStack(spacing: 2) {
            Slider(value: Binding { min(dragged ?? remote.position, max(length, 1)) } set: { dragged = $0 }, in: 0...max(length, 1)) { editing in
                if !editing, let to = dragged {
                    send(.seek(to))
                    dragged = nil
                }
            }
            .tint(.brand).disabled(length <= 0).accessibilityLabel("Position").accessibilityValue(timeLabel(now))
            HStack {
                Text(verbatim: timeLabel(now))
                Spacer()
                Text(verbatim: timeLabel(length))
            }
            .font(.caption.monospacedDigit())
        }
    }

    private func pill(_ text: String, _ command: RemoteCommand) -> some View {
        Button { send(command) } label: { Pill(text: text, back: .raised) }.buttonStyle(.plain)
    }

    private func round(_ label: String, _ size: CGFloat, _ command: RemoteCommand, back: Color = .raised, @ViewBuilder _ drawing: () -> some View) -> some View {
        Button { send(command) } label: { drawing().foregroundStyle(.white).frame(width: size, height: size).background(back, in: .circle).contentShape(.circle) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func send(_ command: RemoteCommand) { Task { await remote.send(command) } }
}
