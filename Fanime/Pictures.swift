import SwiftUI
import UIKit

/// The server's pictures, kept on the phone: an address always shows the same picture.
enum Pictures {
    static let session: URLSession = {
        let settings = URLSessionConfiguration.default
        settings.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 400 << 20)
        settings.requestCachePolicy = .returnCacheDataElseLoad
        settings.timeoutIntervalForRequest = 40
        return URLSession(configuration: settings)
    }()

    static func data(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 {
            session.configuration.urlCache?.removeCachedResponse(for: request) // the next try asks the server again
            throw Refused(status)
        }
        return data
    }

    @MainActor private static let covers = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 120
        return cache
    }()

    @MainActor
    static func cover(_ url: URL) async -> UIImage? {
        if let known = covers.object(forKey: url as NSURL) { return known }
        guard let data = try? await data(url), let picture = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        covers.setObject(picture, forKey: url as NSURL)
        return picture
    }
}

/// A cover that fills its place.
struct Cover: View {
    let url: URL?
    @State private var picture: UIImage?

    var body: some View {
        Color.raised
            .overlay { if let picture { Image(uiImage: picture).resizable().scaledToFill().allowsHitTesting(false) } }
            .clipped()
            .accessibilityHidden(true)
            .task(id: url) { if let url { picture = await Pictures.cover(url) } }
    }
}
