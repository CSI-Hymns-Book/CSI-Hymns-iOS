import Foundation

/// What a shared carol link points at: a song, a church, or (both nil) the whole church list.
struct CarolShareTarget: Equatable, Sendable {
    var churchId: UUID? = nil
    var songId: UUID? = nil

    /// True when everything the link names is in these lists.
    func isIn(churches: [CarolChurch], songs: [CarolSong]) -> Bool {
        (songId == nil || songs.contains { $0.id == songId })
            && (churchId == nil || churches.contains { $0.id == churchId })
    }

    /// The closest screen that can be shown: the song, else its church, else the church list.
    func resolve(churches: [CarolChurch], songs: [CarolSong]) -> CarolShareTarget {
        if let song = songs.first(where: { $0.id == songId }) {
            return CarolShareTarget(churchId: song.churchId, songId: song.id)
        }
        return CarolShareTarget(churchId: churches.first { $0.id == churchId }?.id)
    }
}

/// The links behind the carol QR codes, the same as the Android app's. The web page they open reads
/// the carols live, so a code printed once keeps showing new songs as they are added.
enum CarolShareLink {
    private static let webHost = "projects.reyziehomelab.com"
    private static let webPath = "/app-redirection/carols"
    private static let appScheme = "csihymns"
    private static let appHost = "carol_share"

    static func webURL(churchId: UUID? = nil, songId: UUID? = nil) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = webHost
        components.path = webPath + "/"
        let items = [("church", churchId), ("song", songId)].compactMap { name, id in
            // The web page compares ids as text, and the database writes them in lower case.
            id.map { URLQueryItem(name: name, value: $0.uuidString.lowercased()) }
        }
        components.queryItems = items.isEmpty ? nil : items
        // Every part above is fixed or a UUID, so this cannot fail.
        return components.url!
    }

    /// Reads a web link or the web page's "open in app" link; nil for any other link.
    static func parse(_ url: URL) -> CarolShareTarget? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let scheme = components.scheme?.lowercased()
        let host = components.host?.lowercased()
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        let isWeb = scheme == "https" && host == webHost && path == webPath
        let isApp = scheme == appScheme && host == appHost
        guard isWeb || isApp else { return nil }
        func id(_ name: String) -> UUID? {
            components.queryItems?.first { $0.name == name }?.value.flatMap(UUID.init(uuidString:))
        }
        return CarolShareTarget(churchId: id("church"), songId: id("song"))
    }
}
