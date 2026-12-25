import Foundation

/// The fanime server (../fanime-web/main.go). `base` is e.g. http://mf-asus.local:3002.
struct Api: Equatable, Sendable {
    var base = Server.address

    func lists() async throws -> Lists { try await get("/api/lists", timeout: 30) }
    func disk() async throws -> Disk { try await get("/api/disk") }
    func detail(_ id: Int) async throws -> Detail { try await get("/api/anime?id=\(id)", timeout: 30) }
    func downloads() async throws -> Downloads { try await get("/api/downloads") }
    func settings() async throws -> Settings { try await get("/api/settings") }

    func search(_ words: String) async throws -> [Anime] {
        struct Answer: Decodable { let results: [Anime]? }
        return (try await get("/api/search?q=" + Self.coded(words), timeout: 30) as Answer).results ?? []
    }

    func skips(mal: Int, episode: Int) async throws -> [Section] {
        (try await get("/api/skip-times?malId=\(mal)&ep=\(episode)", timeout: 30) as SkipTimes).sections
    }

    func keep(_ id: Int, inList: Bool) async throws { try await post(inList ? "/api/list/add" : "/api/list/remove", ["id": id]) }

    func save(_ settings: Settings) async throws { try await post("/api/settings", settings) }

    func download(_ id: Int, _ title: String, _ episodes: [Int]) async throws {
        struct Order: Encodable { let mediaId: Int, title: String, episodes: [Int], provider = "auto" }
        try await post("/api/download", Order(mediaId: id, title: title, episodes: episodes))
    }

    /// What the web page with this code is doing. Waits up to ten seconds for something newer than `version`.
    func remote(_ code: String, after version: Int) async throws -> RemoteNews {
        try await get("/api/remote/state?code=\(code)&phone=\(Remote.phone)&name=\(Self.coded(await Remote.name))&v=\(version)", timeout: 20)
    }

    func command(_ code: String, _ command: RemoteCommand) async throws { try await post("/api/remote/command", RemoteOrder(code: code, command: command)) }

    func leave(_ code: String) async throws { try await post("/api/remote/leave", ["code": code, "phone": Remote.phone]) }

    func video(_ id: Int, _ title: String, _ episode: Int) -> URL { url("/video/\(id)/\(episode)?title=" + Self.coded(title)) }

    /// Most pictures come from the server, some straight from their site.
    func picture(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: path.hasPrefix("/") ? base + path : path)
    }

    /// Letters and digits stay, everything else is written as %XX (a "+" would arrive as a space).
    static func coded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))!
    }

    private func url(_ path: String) -> URL { URL(string: base + path)! }

    private func get<Answer: Decodable>(_ path: String, timeout: TimeInterval = 10) async throws -> Answer {
        try JSONDecoder().decode(Answer.self, from: try await send(URLRequest(url: url(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)))
    }

    private func post(_ path: String, _ body: some Encodable) async throws {
        var request = URLRequest(url: url(path), timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        _ = try await send(request)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 { throw Refused(status, data) }
        return data
    }
}
