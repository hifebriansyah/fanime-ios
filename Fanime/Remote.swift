import Foundation
import Observation
import UIKit

/// What the web page is playing (remoteState in ../fanime-web/index.html). Without an anime `id` is 0 and the rest is missing.
struct RemoteState: Decodable, Equatable, Sendable {
    var id: Int
    var title, cover: String?
    var ep: Int?
    var prev, next: Bool?
    var skip: String?
    var blocked, failed: Bool?
    var playing: Bool?
    var time, length, rate, volume: Double?
    var muted, full: Bool?

    /// Where the video is by now: the page tells it only now and then.
    func position(after seconds: Double) -> Double {
        let now = (time ?? 0) + (playing == true ? seconds * (rate ?? 1) : 0)
        guard let length, length > 0 else { return now }
        return min(now, length)
    }
}

struct RemoteNews: Decodable, Sendable {
    let version: Int
    let online: Bool
    let state: RemoteState?
    let ageMs: Double
}

enum RemoteCommand: Equatable {
    case toggle, prev, next, skip, mute, rate, full, close
    case seek(Double), jump(Double), volume(Double)
    case open(Int, Int)
}

/// A command as the server wants it.
struct RemoteOrder: Encodable, Equatable {
    let code, `do`: String
    var value: Double?
    var id, ep: Int?

    init(code: String, command: RemoteCommand) {
        self.code = code
        switch command {
        case let .seek(to): (`do`, value) = ("seek", to)
        case let .jump(by): (`do`, value) = ("jump", by)
        case let .volume(to): (`do`, value) = ("volume", to)
        case let .open(anime, episode): (`do`, id, ep) = ("open", anime, episode)
        default: `do` = "\(command)"
        }
    }
}

/// The web page this phone controls (../fanime-web/remote.go). The page is known by a code of six digits.
@MainActor @Observable
final class Remote {
    var api = Api()
    private(set) var code = UserDefaults.standard.string(forKey: "remoteCode")
    private(set) var state = RemoteState(id: 0)
    private(set) var stateAt = Date.now
    /// nil until the server has answered
    private(set) var online: Bool?
    private(set) var lost = false
    /// something to tell the user once
    var message: String?
    @ObservationIgnored private var last: Task<Bool, Never>?

    nonisolated static let phone: String = {
        if let known = UserDefaults.standard.string(forKey: "remotePhone") { return known }
        let new = UUID().uuidString
        UserDefaults.standard.set(new, forKey: "remotePhone")
        return new
    }()

    static var name: String { UIDevice.current.name }

    /// The six digits in a scanned or typed text.
    nonisolated static func code(in text: String) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).wholeMatch(of: #/(?:fanime://remote/)?([0-9]{3})[ -]?([0-9]{3})/?/#).map { String($0.1 + $0.2) }
    }

    var position: Double { state.position(after: Date.now.timeIntervalSince(stateAt)) }

    /// Connects to a web page; answers what went wrong.
    func join(_ new: String) async -> String? {
        do {
            take(try await api.remote(new, after: 0))
            keep(new)
            return nil
        } catch let error as Refused where error.status == 404 {
            return "This code does not work any more. Open the remote on the web page again."
        } catch {
            return "Can't reach the server: \(error.localizedDescription)"
        }
    }

    func leave() {
        guard let old = code else { return }
        keep(nil)
        Task { try? await api.leave(old) }
    }

    /// Follows the web page until the task is cancelled or the page is gone.
    func listen() async {
        var version = 0
        while !Task.isCancelled, let code {
            do {
                let news = try await api.remote(code, after: version)
                if Task.isCancelled || code != self.code { return }
                version = news.version
                take(news)
            } catch {
                if Task.isCancelled || code != self.code { return }
                if gone(error) { return }
                version = 0
                lost = true
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// One at a time, so commands arrive in the order of the taps.
    @discardableResult
    func send(_ command: RemoteCommand) async -> Bool {
        guard let code else { return false }
        expect(command)
        let before = last, api = api
        let mine = Task {
            _ = await before?.value
            do {
                try await api.command(code, command)
                return true
            } catch {
                if !gone(error) { message = (error as? Refused)?.status == 409 ? "The web page does not answer" : "Error: \(error.localizedDescription)" }
                return false
            }
        }
        last = mine
        return await mine.value
    }

    private func gone(_ error: Error) -> Bool {
        guard let error = error as? Refused, error.status == 404 else { return false }
        if code != nil { message = "The web page was disconnected" }
        keep(nil)
        return true
    }

    private func keep(_ new: String?) {
        code = new
        UserDefaults.standard.set(new, forKey: "remoteCode")
        if new == nil { (state, online) = (RemoteState(id: 0), nil) }
    }

    private func take(_ news: RemoteNews) {
        state = news.state ?? RemoteState(id: 0)
        stateAt = Date.now.addingTimeInterval(-news.ageMs / 1000)
        (online, lost) = (news.online, false)
    }

    /// Shows a change at once; the page's answer follows.
    private func expect(_ command: RemoteCommand) {
        var new = state
        new.time = position
        switch command {
        case .toggle: new.playing = new.playing != true
        case .mute: new.muted = new.muted != true
        case let .seek(to): new.time = to
        case let .jump(by): new.time = min(max(0, position + by), new.length ?? 0)
        case let .volume(to): (new.volume, new.muted) = (to, false)
        default: return
        }
        (state, stateAt) = (new, .now)
    }
}
