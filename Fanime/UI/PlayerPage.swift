import AVKit
import SwiftUI

/// The video over the whole screen. One tap shows or hides the controls, two taps go 5 seconds back or on, a pinch fills the screen.
struct PlayerPage: View {
    @State var playback: Playback
    @State private var controls = true
    /// counts up whenever the controls should stay for another three seconds
    @State private var touched = 0
    @State private var filled = false
    @State private var dragged: Double?
    @State private var jumped: Int?
    @State private var small = SmallWindow()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoLayer(player: playback.player, filled: filled, small: small).ignoresSafeArea().accessibilityHidden(true)
            touch.ignoresSafeArea()
            if controls { overlay.transition(.opacity) } else if playback.waiting, !playback.failed { ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false) }
            offers
        }
        .foregroundStyle(.white)
        .animation(.easeOut(duration: 0.2), value: controls)
        .persistentSystemOverlays(controls ? .automatic : .hidden)
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .onAppear {
            Turns.wide(true)
            playback.start()
        }
        .onDisappear {
            playback.stop()
            Turns.wide(false)
        }
        .task {
            while !Task.isCancelled {
                playback.look()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        .task {
            for await note in NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification).map({ $0.object as? AVPlayerItem }) where note === playback.player.currentItem { playback.ended() }
        }
        .task(id: [touched, playback.playing ? 1 : 0, dragged == nil ? 1 : 0]) {
            guard controls, playback.playing, dragged == nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { controls = false }
        }
    }

    private var touch: some View {
        HStack(spacing: 0) {
            half(-5)
            half(5)
        }
        .simultaneousGesture(MagnifyGesture().onChanged {
            if $0.magnification > 1.12 { filled = true } else if $0.magnification < 0.88 { filled = false }
        })
    }

    private func half(_ seconds: Int) -> some View {
        Color.clear.contentShape(.rect)
            .overlay {
                if jumped == seconds { Text(verbatim: seconds < 0 ? "-5s" : "+5s").font(.headline).padding(.horizontal, 16).padding(.vertical, 10).background(Color.back.opacity(0.7), in: .capsule).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.25), value: jumped)
            .onTapGesture(count: 2) {
                if playback.length <= 0 { return }
                playback.go(to: playback.time + Double(seconds))
                jumped = seconds
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    jumped = nil
                }
            }
            .onTapGesture {
                controls.toggle()
                touched += 1
            }
            .accessibilityElement()
            .accessibilityLabel(controls ? "Hide the controls" : "Show the controls")
            .accessibilityAddTraits(.isButton)
            .accessibilityHidden(seconds > 0)
    }

    private var overlay: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().allowsHitTesting(false)
            VStack {
                HStack(spacing: 12) {
                    round("x", "Close", 42, 20) { dismiss() }
                    Text(verbatim: "\(playback.anime.title) - Ep \(playback.episode)").font(.subheadline.weight(.bold)).lineLimit(1)
                    Spacer(minLength: 0)
                    if AVPictureInPictureController.isPictureInPictureSupported() { round("picture-in-picture-2", "Picture in picture", 42, 19) { small.toggle() } }
                    round(filled ? "minimize-2" : "maximize-2", filled ? "Fit to screen" : "Fill screen", 42, 18) { filled.toggle() }
                }
                Spacer()
                bottom
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            VStack(spacing: 14) {
                HStack(spacing: 26) {
                    round("skip-back", "Previous episode", 52, 22) { playback.play(playback.episode - 1) }.disabled(!playback.hasPrevious).opacity(playback.hasPrevious ? 1 : 0.35)
                    Button { act { playback.toggle() } } label: {
                        Group { if playback.waiting, playback.playing, !playback.failed { ProgressView().tint(.white) } else { Icon(playback.playing ? "pause" : "play", size: 28) } }
                            .frame(width: 64, height: 64).background(Color.back.opacity(0.65), in: .circle).overlay { Circle().strokeBorder(.white.opacity(0.35)) }.contentShape(.circle)
                    }
                    .buttonStyle(.plain).accessibilityLabel(playback.playing ? "Pause" : "Play")
                    round("skip-forward", "Next episode", 52, 22) { playback.play(playback.episode + 1) }.disabled(!playback.hasNext).opacity(playback.hasNext ? 1 : 0.35)
                }
                if playback.failed { Text(verbatim: "This episode could not be played.").font(.subheadline).foregroundStyle(Color.bad) }
            }
        }
    }

    private var bottom: some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(timeLabel(dragged ?? playback.time)) / \(timeLabel(playback.length))").font(.caption.monospacedDigit())
            Slider(value: Binding { min(dragged ?? playback.time, max(playback.length, 1)) } set: { dragged = $0 }, in: 0...max(playback.length, 1)) { editing in
                if !editing, let to = dragged {
                    playback.go(to: to)
                    dragged = nil
                }
                touched += 1
            }
            .tint(.brand).disabled(playback.length <= 0)
            .accessibilityLabel("Position").accessibilityValue(timeLabel(playback.time))
            Button { act { playback.nextRate() } } label: {
                Text(verbatim: rateLabel(playback.rate)).font(.caption.weight(.bold)).frame(minWidth: 46, minHeight: 32).background(Color.back.opacity(0.65), in: .rect(cornerRadius: 8)).overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.35)) }.frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel("Playback speed").accessibilityValue(rateLabel(playback.rate))
        }
    }

    /// Skip Intro, Skip Outro and the next episode: these are there with and without the controls.
    private var offers: some View {
        let offer = playback.offer, next = playback.episode + 1
        return HStack(spacing: 8) {
            if let left = playback.countdown {
                pill("Next: Ep \(next) (\(left)s) — Play") { playback.play(next) }
                pill("Cancel") { playback.cancelNext() }
            } else {
                if let section = offer.skip { pill("Skip \(section.name) →") { playback.go(to: section.end) } }
                if offer.next { pill("Next Ep \(next) →") { playback.play(next) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.trailing, 20).padding(.bottom, 68)
    }

    private func pill(_ text: String, _ action: @escaping () -> Void) -> some View {
        Button { act(action) } label: {
            Text(verbatim: text).font(.footnote.weight(.bold)).monospacedDigit().padding(.horizontal, 14).frame(minHeight: 40).background(Color.back.opacity(0.88), in: .rect(cornerRadius: 10)).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.brand) }.contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func round(_ icon: String, _ label: String, _ size: CGFloat, _ drawing: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button { act(action) } label: { Icon(icon, size: drawing).frame(width: size, height: size).background(Color.back.opacity(0.65), in: .circle).frame(minWidth: 44, minHeight: 44).contentShape(.circle) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func act(_ action: () -> Void) {
        touched += 1
        action()
    }
}

/// Picture in picture.
@MainActor
final class SmallWindow {
    fileprivate var controller: AVPictureInPictureController?

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive { controller.stopPictureInPicture() } else { controller.startPictureInPicture() }
    }
}

private struct VideoLayer: UIViewRepresentable {
    let player: AVPlayer
    let filled: Bool
    let small: SmallWindow

    final class Screen: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var video: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> Screen {
        let screen = Screen()
        screen.video.player = player
        if AVPictureInPictureController.isPictureInPictureSupported() {
            small.controller = AVPictureInPictureController(playerLayer: screen.video)
            small.controller?.canStartPictureInPictureAutomaticallyFromInline = true
        }
        return screen
    }

    func updateUIView(_ screen: Screen, context: Context) { screen.video.videoGravity = filled ? .resizeAspectFill : .resizeAspect }
}
