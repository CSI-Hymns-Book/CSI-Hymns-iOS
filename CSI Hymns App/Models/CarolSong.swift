import Foundation

/// Lyrics/text carol inside a church (hymn-style reader).
public struct CarolSong: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public let churchId: UUID
    public let title: String
    public let songNumber: String?
    public let lyrics: String
    public let scale: String
    public let createdByUserId: UUID
    public let createdAt: Date
    public let updatedAt: Date?
    /// "Lyrics Composition By": optional free text, empty means not given.
    public let lyricsBy: String?
    /// "Music Composition By": optional free text, empty means not given.
    public let musicBy: String?
    
    enum CodingKeys: String, CodingKey {
        case id, title, lyrics, scale
        case churchId = "church_id"
        case songNumber = "song_number"
        case createdByUserId = "created_by_user_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case lyricsBy = "lyrics_by"
        case musicBy = "music_by"
    }
    
    public var hasLyrics: Bool {
        !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    public init(
        id: UUID = UUID(),
        churchId: UUID,
        title: String,
        songNumber: String? = nil,
        lyrics: String,
        scale: String = "C Major",
        createdByUserId: UUID,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        lyricsBy: String? = nil,
        musicBy: String? = nil
    ) {
        self.id = id
        self.churchId = churchId
        self.title = title
        self.songNumber = songNumber
        self.lyrics = lyrics
        self.scale = scale
        self.createdByUserId = createdByUserId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lyricsBy = CarolCredits.normalize(lyricsBy)
        self.musicBy = CarolCredits.normalize(musicBy)
    }

    /// The credits that were filled in, as (label, name) in display order.
    public var creditLines: [(label: String, name: String)] {
        CarolCredits.lines(lyricsBy: lyricsBy, musicBy: musicBy)
    }
}

public enum CarolCredits {
    public static let lyricsLabel = "Lyrics Composition By"
    public static let musicLabel = "Music Composition By"

    /// Trims a credit typed in the form; blank means "not given" and becomes nil.
    public static func normalize(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func lines(lyricsBy: String?, musicBy: String?) -> [(label: String, name: String)] {
        var result: [(label: String, name: String)] = []
        if let name = normalize(lyricsBy) { result.append((lyricsLabel, name)) }
        if let name = normalize(musicBy) { result.append((musicLabel, name)) }
        return result
    }
}
