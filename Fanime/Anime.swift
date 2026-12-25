import Foundation

struct Anime: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let idMal: Int?
    let studio, cover, status: String?
    let episodes, airedEpisodes: Int?
    let downloadedEps: [Int]?

    var downloaded: Int { downloadedEps?.count ?? 0 }

    /// "Shaft • FINISHED", or how many episodes there are.
    var line: String {
        let known = [studio, status == "Unknown" ? nil : status].compactMap(\.self).filter { !$0.isEmpty }
        if !known.isEmpty { return known.joined(separator: " • ") }
        let count = [airedEpisodes, episodes].compactMap(\.self).first { $0 > 0 }
        return "\(count.map(String.init) ?? "?") eps"
    }
}

/// `today` and `trending` are the web page's Today and Week.
struct Lists: Decodable, Equatable, Sendable {
    let myList, today, trending: [Anime]?

    var tabs: [[Anime]] { [myList ?? [], today ?? [], trending ?? []] }
}

struct Job: Decodable, Equatable, Sendable {
    let mediaId: Int
    let title: String
    let episode: Int
    let state: String
    let downloadedBytes, totalBytes: Double?
    let speedBps: Double?
    let percent: Int?
    let error: String?
    /// enough is here to start watching
    let playable: Bool?

    /// it is on its way or waits for its turn
    var going: Bool { ["queued", "fetching", "downloading"].contains(state) }
}

struct Episode: Decodable, Equatable, Identifiable, Sendable {
    let number: Int
    let downloaded: Bool
    let sizeBytes: Double?
    let downloadJob: Job?

    var id: Int { number }
    /// it can be played before the download is complete
    var early: Bool { !downloaded && downloadJob?.state == "downloading" && downloadJob?.playable == true }
    var playable: Bool { downloaded || early }

    enum Tone { case plain, busy, waiting, bad }

    /// What the page says under the episode's number.
    var status: (text: String, tone: Tone) {
        if downloaded { return ("Downloaded • \(sizeLabel(sizeBytes ?? 0))", .plain) }
        guard let job = downloadJob else { return ("Tap to download", .plain) }
        switch job.state {
        case "fetching": return ("Fetching URL...", .busy)
        case "downloading": return (job.progress + (early ? " • Tap to play" : ""), .busy)
        case "queued": return ("Queued", .waiting)
        case "error": return ("Error: \(job.error ?? "failed")", .bad)
        default: return ("Tap to download", .plain)
        }
    }
}

extension Job {
    var part: Double {
        guard let downloadedBytes, let totalBytes, totalBytes > 0 else { return 0 }
        return min(1, max(0, downloadedBytes / totalBytes))
    }

    /// "42% • 80.1 MB / 190.5 MB • 1.0 MB/s"
    var progress: String {
        let size = sizeLabel(downloadedBytes ?? 0) + ((totalBytes ?? 0) > 0 ? " / \(sizeLabel(totalBytes!))" : "")
        return ["\(percent ?? 0)%", size, speedLabel(speedBps ?? 0)].filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

struct Detail: Decodable, Equatable, Sendable {
    let anime: Anime
    let description: String?
    let inList: Bool
    let episodes: [Episode]?

    var all: [Episode] { episodes ?? [] }
    /// what "All Missing Episodes" asks for
    var missing: [Int] { all.filter { !$0.downloaded && $0.downloadJob?.going != true }.map(\.number) }
    /// what "Latest Episode Only" asks for
    var latest: [Int] { all.max { $0.number < $1.number }.map { $0.downloaded || $0.downloadJob?.going == true ? [] : [$0.number] } ?? [] }
}

struct Finished: Decodable, Equatable, Sendable {
    let mediaId: Int
    let title: String
    let episode: Int
    let state: String
    let sizeBytes: Double?
    let auto: Bool?
    let error: String?
    let completedAt: Double?
}

struct Downloads: Decodable, Equatable, Sendable {
    let active: Job?
    let queue: [Job]?
    let history: [Finished]?

    var going: [Job] { [active].compactMap(\.self) + (queue ?? []) }
}

/// What the app shows of the server's settings.
struct Settings: Codable, Equatable, Sendable {
    var aniListUser: String
    var rateLimitKBps: Int
    var autoDlEnabled: Bool
    var autoDlIntervalMin: Int?

    static let speeds = [512, 1024, 2048, 0]

    static func speed(_ limit: Int) -> String {
        switch limit {
        case 0: "Unlimited"
        case 512: "500 KB/s"
        case 1024: "1 MB/s (Default)"
        case 2048: "2 MB/s"
        default: "\(limit) KB/s"
        }
    }
}

/// The server's texts come with a little HTML.
func plain(_ html: String) -> String {
    var text = html.replacing(#/<br\s*/?>\s*/#.ignoresCase(), with: "\n").replacing(#/<[^>]+>/#, with: "")
    for (code, letter) in [("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&mdash;", "—"), ("&ndash;", "–"), ("&hellip;", "…"), ("&amp;", "&")] {
        text = text.replacingOccurrences(of: code, with: letter)
    }
    return text.replacing(#/\n\s*\n+/#, with: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
}

func sizeLabel(_ bytes: Double) -> String { String(format: "%.1f MB", bytes / 1_048_576) }

func speedLabel(_ bytes: Double) -> String {
    if bytes <= 0 { return "" }
    return bytes >= 1_048_576 ? String(format: "%.1f MB/s", bytes / 1_048_576) : String(format: "%.0f KB/s", bytes / 1024)
}
