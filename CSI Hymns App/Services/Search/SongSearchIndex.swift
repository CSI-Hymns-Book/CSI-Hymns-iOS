import Foundation

/// Search over a list of songs (hymns, keerthanes, MT hymns or carols) that copes with speech and
/// loose spelling. Each song is prepared once; a query then finds words in the number, title,
/// meter or scale and the lyrics, by sound across English and Kannada, and ranks the best first.
/// Pure Foundation, so it is checked in `scripts/festive-logic-check`.
nonisolated struct SongSearchIndex<Song: Sendable>: Sendable {
    /// Words people say around a song that are not part of it ("hymn number 12").
    private static var fillerWords: Set<String> {
        SongSearchFiller.words
    }

    /// Up to this many words, every word has to match.
    private static var strictWordCount: Int { 2 }
    /// In a longer phrase, this share of the words is enough, so one misheard word is forgiven.
    private static var looseMatchShare: Double { 0.6 }

    private struct Item: Sendable {
        let song: Song
        let entry: CarolSearch.Entry
    }

    private struct Ranked {
        let song: Song
        let score: Int
        let position: Int
    }

    private let items: [Item]

    /// `describe` gives each song's heading (title, number, meter or scale), its number and its lyrics.
    init(songs: [Song], describe: (Song) -> (heading: String, number: String, body: String)) {
        var wordKeys: [Substring: String] = [:]
        items = songs.map { song in
            let parts = describe(song)
            return Item(song: song, entry: CarolSearch.entry(heading: parts.heading, number: parts.number, body: parts.body, cache: &wordKeys))
        }
    }

    /// The songs matching `query`, best first (ties keep the list's order), or nil when the query
    /// has no words to search for.
    func search(_ query: String) -> [Song]? {
        let words = Self.searchWords(query)
        guard !words.isEmpty else { return nil }
        let needed = Self.wordsNeeded(outOf: words.count)
        return items.enumerated()
            .compactMap { position, item -> Ranked? in
                let hits = words.map { CarolSearch.hit($0, in: item.entry) }
                guard hits.filter({ $0 != .none }).count >= needed else { return nil }
                return Ranked(song: item.song, score: hits.reduce(0) { $0 + $1.rawValue }, position: position)
            }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.position < $1.position }
            .map(\.song)
    }

    /// The query's words without filler; a query made only of filler keeps its words.
    private static func searchWords(_ query: String) -> [String] {
        let words = CarolSearch.tokens(query)
        let meaningful = words.filter { !fillerWords.contains($0) }
        return meaningful.isEmpty ? words : meaningful
    }

    private static func wordsNeeded(outOf count: Int) -> Int {
        count <= strictWordCount ? count : Int((Double(count) * looseMatchShare).rounded(.up))
    }
}

/// Kept outside the generic type, which cannot hold stored statics.
private nonisolated enum SongSearchFiller {
    static let words: Set<String> = Set([
        "hymn", "hymns", "number", "no", "num", "song", "songs", "keerthane", "keerthana", "kirtane",
        "keertane", "mt", "carol", "carols", "please", "open", "show", "find", "search", "नंबर", "गीत"
    ].map(CarolSearch.plain))
}

typealias HymnSearchIndex = SongSearchIndex<Hymn>

extension SongSearchIndex where Song == Hymn {
    nonisolated init(hymns: [Hymn]) {
        self.init(songs: hymns) { hymn in
            let number = String(hymn.number)
            return (heading: [hymn.title, number, hymn.signature].joined(separator: " "),
                    number: number,
                    body: hymn.lyricsKannada + "\n" + hymn.lyricsEnglish)
        }
    }
}

extension SongSearchIndex where Song == CarolSong {
    nonisolated init(carols: [CarolSong]) {
        self.init(songs: carols) { song in
            let parts = CarolBilingual.split(song.lyrics)
            return (heading: [song.title, song.songNumber ?? "", song.scale].joined(separator: " "),
                    number: song.songNumber ?? "",
                    body: parts.kannada + "\n" + (parts.english ?? ""))
        }
    }
}

/// Keeps one carol index while the song list stays the same, so voice search over carols does not
/// prepare every song again on each word heard.
@MainActor
final class CarolSearchCache {
    private var indexedSongs: [CarolSong] = []
    private var index: SongSearchIndex<CarolSong>?

    /// The songs matching `query`, best first, or nil when there is nothing to search for.
    func search(_ songs: [CarolSong], query: String) -> [CarolSong]? {
        guard !CarolSearch.tokens(query).isEmpty else { return nil }
        if index == nil || songs != indexedSongs {
            indexedSongs = songs
            index = SongSearchIndex(carols: songs)
        }
        return index?.search(query)
    }
}
