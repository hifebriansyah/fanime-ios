import SwiftUI

/// One anime and its episodes. The server is asked again and again, so downloads show how far they are.
struct AnimePage: View {
    let api: Api
    let remote: Remote
    let id: Int
    let title: String
    let cover: String?
    /// opens the remote control
    let onRemote: () -> Void
    @State private var detail: Detail?
    @State private var failed: String?
    @State private var newestFirst = true
    @State private var inList: Bool?
    @State private var saving = false
    @State private var asking = false
    @State private var whole = false
    @State private var watching: Watching?
    @State private var message: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                hero.padding(12)
                if let detail {
                    ForEach(newestFirst ? detail.all.reversed() : detail.all) { episode in
                        Button { tap(episode) } label: { EpisodeRow(episode: episode) }.buttonStyle(.plain)
                        Divider().overlay(Color.line).padding(.leading, 16)
                    }
                } else if let failed {
                    Note(text: failed)
                } else {
                    Loader().padding(40)
                }
            }
            .frame(maxWidth: 820).frame(maxWidth: .infinity)
        }
        .refreshable { await load() }
        .page("")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                IconButton(icon: "download", label: "Download episodes") { asking = true }.disabled(detail == nil)
                IconButton(icon: "arrow-up-down", label: newestFirst ? "Oldest first" : "Newest first") { newestFirst.toggle() }
                Button(action: keep) { Icon(inList == true ? "bookmark-filled" : "bookmark").foregroundStyle(inList == true ? Color.brand : .ink).frame(width: 40, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).disabled(inList == nil || saving).accessibilityLabel(inList == true ? "Remove from My List" : "Add to My List")
            }
        }
        .confirmationDialog("Download Episodes", isPresented: $asking, titleVisibility: .visible) {
            Button("All Missing Episodes") { download(detail?.missing ?? []) }
            Button("Latest Episode Only") { download(detail?.latest ?? []) }
        }
        .toast($message)
        .task(id: phase == .active && watching == nil) {
            while !Task.isCancelled, phase == .active, watching == nil {
                await load()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
        .fullScreenCover(item: $watching) { PlayerPage(playback: Playback($0, api: api)) }
    }

    private var hero: some View {
        HStack(alignment: .top, spacing: 12) {
            Cover(url: api.picture(detail?.anime.cover ?? cover)).frame(width: 96, height: 144).clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: detail?.anime.title ?? title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: detail?.anime.line ?? "Loading...").font(.caption).foregroundStyle(Color.muted)
                let words = plain(detail?.description ?? "")
                if !words.isEmpty {
                    Text(verbatim: words).font(.caption).foregroundStyle(Color(hex: 0xCBD5E1)).lineLimit(whole ? nil : 5)
                        .contentShape(.rect).onTapGesture { withAnimation { whole.toggle() } }.accessibilityHint(whole ? "Shows less" : "Shows all of it")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.brand) }
    }

    private func load() async {
        do {
            let new = try await api.detail(id)
            if Task.isCancelled { return }
            if new != detail { detail = new }
            if !saving, inList != new.inList { inList = new.inList }
            failed = nil
        } catch {
            if !Task.isCancelled { failed = "Error: \(error.localizedDescription)" }
        }
    }

    private func tap(_ episode: Episode) {
        guard let detail else { return }
        if episode.playable, remote.code != nil {
            Task { if await remote.send(.open(id, episode.number)) { onRemote() } }
        } else if episode.playable {
            watching = Watching(anime: detail.anime, episode: episode.number, downloaded: detail.all.filter(\.playable).map(\.number), early: detail.all.first(where: \.early)?.number)
        } else if episode.downloadJob?.going != true {
            download([episode.number])
        }
    }

    private func download(_ episodes: [Int]) {
        guard let detail else { return }
        if episodes.isEmpty { return message = "Nothing new to download" }
        Task {
            do {
                try await api.download(id, detail.anime.title, episodes)
                message = "Queued \(episodes.count) ep(s)"
                await load()
            } catch {
                message = "Error: \(error.localizedDescription)"
            }
        }
    }

    private func keep() {
        guard let now = inList else { return }
        saving = true
        Task {
            do {
                try await api.keep(id, inList: !now)
                inList = !now
                message = now ? "Removed from My List" : "Added to My List"
            } catch {
                message = "List update failed: \(error.localizedDescription)"
            }
            saving = false
        }
    }
}

private struct EpisodeRow: View {
    let episode: Episode

    var body: some View {
        let status = episode.status
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "Episode \(episode.number)").font(.subheadline.weight(.semibold)).foregroundStyle(episode.playable ? Color.ink : .muted)
                Text(verbatim: status.text).font(.caption.monospacedDigit()).foregroundStyle(tint(status.tone)).lineLimit(2).multilineTextAlignment(.leading)
                if let job = episode.downloadJob, job.state == "downloading", !episode.downloaded { ProgressView(value: Double(min(100, max(0, job.percent ?? 0))), total: 100).tint(Color(hex: 0x3B82F6)).padding(.top, 3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if episode.playable { Icon("play", size: 18).foregroundStyle(Color.brand) } else if episode.downloadJob?.going != true { Icon("download", size: 17).foregroundStyle(Color.muted) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func tint(_ tone: Episode.Tone) -> Color {
        switch tone {
        case .plain: .muted
        case .busy: .busy
        case .waiting: .waiting
        case .bad: .bad
        }
    }
}
