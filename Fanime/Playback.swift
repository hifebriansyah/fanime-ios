import AVFoundation
import Foundation
import Observation

/// The opening or the ending of an episode, in seconds.
struct Section: Equatable, Sendable {
    let name: String
    let start, end: Double
}

/// AniSkip's answer, passed on by the server.
struct SkipTimes: Decodable {
    struct Result: Decodable {
        struct Interval: Decodable { let startTime, endTime: Double }
        let skipType: String
        let interval: Interval?
    }

    let results: [Result]?

    var sections: [Section] {
        (results ?? []).compactMap {
            guard let time = $0.interval, time.endTime > time.startTime else { return nil }
            return Section(name: $0.skipType == "op" ? "Intro" : $0.skipType == "ed" ? "Outro" : $0.skipType.uppercased(), start: time.startTime, end: time.endTime)
        }
    }
}

/// Which buttons the player offers at this moment; same rules as the web page.
struct Offer: Equatable {
    var skip: Section?
    var next = false

    init(at time: Double, of length: Double, _ sections: [Section], hasNext: Bool) {
        guard let now = sections.first(where: { time >= $0.start && time < $0.end - 1 }) else { return }
        let outro = now.name == "Outro"
        // after the ending something may still come
        let more = outro && length > 0 && now.end < length - 10
        if !outro || more || !hasNext { skip = now }
        next = outro && hasNext
    }
}

func timeLabel(_ seconds: Double) -> String {
    let all = seconds.isFinite ? max(0, Int(seconds)) : 0
    let rest = String(format: "%02d", all % 60)
    return all >= 3600 ? "\(all / 3600):\(String(format: "%02d", all / 60 % 60)):\(rest)" : "\(all / 60):\(rest)"
}

func rateLabel(_ rate: Float) -> String { "\(rate.formatted(.number.locale(Locale(identifier: "en")))) x".replacing(" ", with: "") }

/// What to play: one episode of an anime, and which others are there.
struct Watching: Identifiable {
    let anime: Anime
    let episode: Int
    let downloaded: [Int]
    /// the one of them that is still being downloaded
    var early: Int?
    var id: Int { episode }
}

@MainActor @Observable
final class Playback {
    nonisolated static let rates: [Float] = [1, 1.25, 1.5, 2, 0.75]

    let player = AVPlayer()
    let anime: Anime
    private(set) var episode: Int
    private(set) var time = 0.0
    private(set) var length = 0.0
    private(set) var playing = false
    private(set) var waiting = true
    private(set) var failed = false
    private(set) var rate: Float = 1
    /// How much of the playing episode is on the server; less than 1 while it is still being downloaded.
    private(set) var part = 1.0
    /// seconds until the next episode starts by itself
    private(set) var countdown: Int?
    private var sections: [Section] = []
    private let api: Api
    private let downloaded: Set<Int>
    private let early: Int?
    @ObservationIgnored private var counting: Task<Void, Never>?
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?

    init(_ watching: Watching, api: Api) {
        anime = watching.anime
        episode = watching.episode
        downloaded = Set(watching.downloaded)
        early = watching.early
        self.api = api
    }

    var hasNext: Bool { downloaded.contains(episode + 1) }
    var hasPrevious: Bool { downloaded.contains(episode - 1) }
    var offer: Offer { countdown == nil ? Offer(at: time, of: length, sections, hasNext: hasNext) : Offer(at: 0, of: 0, [], hasNext: false) }

    func start() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        play(episode)
    }

    func stop() {
        cancelNext()
        asking?.cancel()
        following?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func play(_ number: Int) {
        cancelNext()
        episode = number
        (time, length, failed, waiting, sections) = (0, 0, false, true, [])
        following?.cancel()
        part = 1
        if number == early {
            let id = anime.id
            follow { $0.active.flatMap { $0.mediaId == id && $0.episode == number ? min(0.999, $0.part) : nil } ?? 1 }
        }
        // the address has no extension, so AVFoundation is told what it is
        let item = AVPlayerItem(asset: AVURLAsset(url: api.video(anime.id, anime.title, number), options: [AVURLAssetOverrideMIMETypeKey: "video/mp4"]))
        item.audioTimePitchAlgorithm = .timeDomain
        player.replaceCurrentItem(with: item)
        player.defaultRate = rate
        player.play()
        asking?.cancel()
        guard let mal = anime.idMal, mal > 0 else { return }
        asking = Task {
            let found = try? await api.skips(mal: mal, episode: number)
            if !Task.isCancelled, let found { sections = found }
        }
    }

    /// Asks how far the download is, until it is over.
    private func follow(_ ask: @escaping @MainActor (Downloads) -> Double) {
        part = 0
        following = Task {
            while !Task.isCancelled, part < 1 {
                if let now = try? await api.downloads(), !Task.isCancelled { part = ask(now) }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Reads where the player is; the screen calls it a few times a second.
    func look() {
        guard let item = player.currentItem else { return }
        let now = player.currentTime().seconds, all = item.duration.seconds
        if now.isFinite, now != time { time = now }
        if all.isFinite, all != length { length = all }
        let status = (playing: player.timeControlStatus != .paused, waiting: player.timeControlStatus == .waitingToPlayAtSpecifiedRate || item.status == .unknown, failed: item.status == .failed)
        if status.playing != playing { playing = status.playing }
        if status.waiting != waiting { waiting = status.waiting }
        if status.failed != failed { failed = status.failed }
    }

    func toggle() {
        cancelNext()
        if failed { return play(episode) }
        if playing {
            player.pause()
        } else {
            if length > 0, time > length - 0.5 { go(to: 0) }
            player.play()
        }
        look()
    }

    func go(to seconds: Double) {
        cancelNext()
        // while it is still being downloaded, only the part that is on the server can be reached
        let end = part < 1 ? max(time, length * part - 30) : length
        let target = min(max(0, seconds), length > 0 ? end : seconds)
        time = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func nextRate() {
        rate = Self.rates[((Self.rates.firstIndex(of: rate) ?? 0) + 1) % Self.rates.count]
        player.defaultRate = rate
        if playing { player.rate = rate }
    }

    /// The episode is over: the next one starts in five seconds.
    func ended() {
        guard hasNext, countdown == nil else { return }
        countdown = 5
        counting = Task {
            while let left = countdown, left > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                countdown = left - 1
            }
            play(episode + 1)
        }
    }

    func cancelNext() {
        counting?.cancel()
        counting = nil
        countdown = nil
    }
}
