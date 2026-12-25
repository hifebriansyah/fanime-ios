import Foundation

/// The fanime server's address, kept on the phone.
enum Server {
    static let standard = "http://mf-asus.local:3002"

    static var address: String {
        get { UserDefaults.standard.string(forKey: "server") ?? standard }
        set { UserDefaults.standard.set(newValue, forKey: "server") }
    }
}

/// "mf-asus.local" or "http://192.168.1.5:3002/" as the start of every address; nil when it is not one. Without a port it is 3002.
func serverAddress(_ text: String) -> String? {
    var typed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    while typed.hasSuffix("/") { typed.removeLast() }
    guard let m = typed.wholeMatch(of: #/(?:(https?)://)?([a-z0-9.-]+|\[[0-9a-f:.]+\])(?::([0-9]{1,5}))?/#) else { return nil }
    if let port = m.3 {
        guard let number = Int(port), (1...65535).contains(number) else { return nil }
        return "\(m.1 ?? "http")://\(m.2):\(port)"
    }
    return m.1.map { "\($0)://\(m.2)" } ?? "http://\(m.2):3002"
}

/// What the server said about a request it refused.
struct Refused: LocalizedError {
    let message: String
    let status: Int
    var errorDescription: String? { message }

    init(_ status: Int, _ body: Data = Data()) {
        self.status = status
        let text = String(decoding: body.prefix(400), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        message = text.isEmpty || text.count > 200 ? "The server answered \(status)" : text
    }
}

/// How full the server's disk is.
struct Disk: Decodable, Equatable, Sendable {
    let freeBytes, totalBytes: Double
    let freePercent: Int

    var words: String {
        let gb = 1024.0 * 1024 * 1024
        return String(format: "HDD Free: %.1f / %.1f GB (%d%%)", freeBytes / gb, totalBytes / gb, freePercent)
    }
}
