import Foundation

// Bilingual carol search. Typing English finds Kannada songs (and the other way round) by
// matching a rough roman spelling of the Kannada text. Pure Foundation, so it is checked in
// `scripts/festive-logic-check`.

/// Lyrics that carry an English translation after a divider.
nonisolated enum CarolBilingual {
    static let divider = "\n\n---\n\nEnglish Translation:\n"

    /// Splits stored lyrics into the Kannada text and the English translation, if there is one.
    static func split(_ lyrics: String) -> (kannada: String, english: String?) {
        for separator in [divider, "\n\n---\n\nEnglish:\n", "\n\n---\n\n"] {
            let parts = lyrics.components(separatedBy: separator)
            if parts.count > 1 { return (parts[0].trimmingCharacters(in: .whitespacesAndNewlines), parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        return (lyrics, nil)
    }

    /// The reverse of `split`: the single string a song stores.
    static func join(kannada: String, english: String) -> String {
        let k = kannada.trimmingCharacters(in: .whitespacesAndNewlines)
        let e = english.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty ? k : "\(k)\(divider)\(e)"
    }
}

/// A rough roman spelling of Kannada text, good enough to compare with how people type it.
nonisolated enum KannadaRoman {
    private static let vowels: [UInt32: String] = [
        0x0C85: "a", 0x0C86: "aa", 0x0C87: "i", 0x0C88: "ii", 0x0C89: "u", 0x0C8A: "uu", 0x0C8B: "ru",
        0x0C8E: "e", 0x0C8F: "ee", 0x0C90: "ai", 0x0C92: "o", 0x0C93: "oo", 0x0C94: "au"
    ]
    private static let signs: [UInt32: String] = [
        0x0CBE: "aa", 0x0CBF: "i", 0x0CC0: "ii", 0x0CC1: "u", 0x0CC2: "uu", 0x0CC3: "ru",
        0x0CC6: "e", 0x0CC7: "ee", 0x0CC8: "ai", 0x0CCA: "o", 0x0CCB: "oo", 0x0CCC: "au"
    ]
    private static let consonants: [UInt32: String] = [
        0x0C95: "k", 0x0C96: "kh", 0x0C97: "g", 0x0C98: "gh", 0x0C99: "ng", 0x0C9A: "ch", 0x0C9B: "chh",
        0x0C9C: "j", 0x0C9D: "jh", 0x0C9E: "ny", 0x0C9F: "t", 0x0CA0: "th", 0x0CA1: "d", 0x0CA2: "dh",
        0x0CA3: "n", 0x0CA4: "t", 0x0CA5: "th", 0x0CA6: "d", 0x0CA7: "dh", 0x0CA8: "n", 0x0CAA: "p",
        0x0CAB: "ph", 0x0CAC: "b", 0x0CAD: "bh", 0x0CAE: "m", 0x0CAF: "y", 0x0CB0: "r", 0x0CB1: "r",
        0x0CB2: "l", 0x0CB3: "l", 0x0CB5: "v", 0x0CB6: "sh", 0x0CB7: "sh", 0x0CB8: "s", 0x0CB9: "h"
    ]
    private static let virama: UInt32 = 0x0CCD, anusvara: UInt32 = 0x0C82, visarga: UInt32 = 0x0C83

    /// Kannada letters become roman letters and Kannada digits become 0-9; everything else is kept.
    static func transliterate(_ text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        var out = ""
        var i = 0
        while i < scalars.count {
            let v = scalars[i].value
            if let base = consonants[v] {
                out += base
                let next = i + 1 < scalars.count ? scalars[i + 1].value : 0
                if let sign = signs[next] { out += sign; i += 2 } else if next == virama { i += 2 } else { out += "a"; i += 1 }
                continue
            }
            if let vowel = vowels[v] { out += vowel }
            else if v == anusvara { out += "m" }
            else if v == visarga { out += "h" }
            else if (0x0CE6...0x0CEF).contains(v) { out += String(v - 0x0CE6) }
            else if v == 0x200C || v == 0x200D { /* joiners carry no sound */ }
            else { out.unicodeScalars.append(scalars[i]) }
            i += 1
        }
        return out
    }
}

/// Hindi script (Devanagari) laid over the Kannada letters. Unicode puts the two alphabets in the
/// same order, so each Devanagari letter is the Kannada letter 0x380 further on. Apple's speech
/// recognizer has no Kannada, so Kannada speech comes back through its Hindi one in this script.
nonisolated enum IndicScript {
    private static let devanagari: ClosedRange<UInt32> = 0x0900...0x097F
    private static let kannadaOffset: UInt32 = 0x0380
    private static let dandas: Set<UInt32> = [0x0964, 0x0965]

    /// `text` with every Devanagari letter swapped for its Kannada twin; full stops become spaces.
    static func toKannada(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { devanagari.contains($0.value) }) else { return text }
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if dandas.contains(v) {
                out.append(" ")
            } else if devanagari.contains(v), let kannada = Unicode.Scalar(v + kannadaOffset) {
                out.append(kannada)
            } else {
                out.append(scalar)
            }
        }
        return String(out)
    }
}

nonisolated enum CarolSearch {
    private static let minConsonants = 3

    /// Lower case, no accents or width differences, single spaces, Kannada and Hindi digits as 0-9,
    /// Hindi script as Kannada script.
    static func plain(_ text: String) -> String {
        var mapped = String.UnicodeScalarView()
        for scalar in IndicScript.toKannada(text).unicodeScalars {
            if (0x0CE6...0x0CEF).contains(scalar.value), let digit = Unicode.Scalar(0x30 + scalar.value - 0x0CE6) {
                mapped.append(digit)
            } else {
                mapped.append(scalar)
            }
        }
        // Only Latin accents are removed: stripping every combining mark would eat Kannada vowel signs.
        let decomposed = String(mapped).lowercased().decomposedStringWithCanonicalMapping
        // Recompose afterwards: decomposing splits Kannada vowel signs (ೊ = ೆ + ೂ), which would change their sound.
        let unaccented = String(String.UnicodeScalarView(decomposed.unicodeScalars.filter { !(0x0300...0x036F).contains($0.value) }))
            .precomposedStringWithCanonicalMapping
        return unaccented.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// One word as a sound-alike key: Kannada becomes roman, then spelling variants are folded
    /// together (Jesus = Yesu, "aa" = "a", "bh" = "b", "ch" = "k") and repeats collapse.
    static func phoneticKey(_ word: String) -> String {
        var s = KannadaRoman.transliterate(IndicScript.toKannada(word))
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        s = String(s.unicodeScalars.filter { $0.isASCII && CharacterSet.alphanumerics.contains($0) }.map(Character.init))
        for (from, to) in [("chh", "k"), ("sh", "s"), ("ch", "k"), ("kh", "k"), ("gh", "g"), ("th", "t"), ("dh", "d"), ("bh", "b"), ("ph", "p"), ("jh", "y"), ("ks", "x")] {
            s = s.replacingOccurrences(of: from, with: to)
        }
        let mapped = s.map { ch -> Character in
            switch ch {
            case "c", "q": return "k"
            case "w": return "v"
            case "z", "j": return "y"
            default: return ch
            }
        }
        var out = ""
        for ch in mapped where ch != out.last { out.append(ch) }
        return out
    }

    /// `phoneticKey` without its vowels: the loosest key, for speech that gets vowels wrong.
    static func consonantKey(_ key: String) -> String {
        String(key.filter { !"aeiou".contains($0) })
    }

    /// The sound-alike keys of every word in `text`. Lyrics repeat words a lot, so each distinct
    /// word is worked out once and reused through `cache`.
    private static func phoneticWordList(_ text: String, cache: inout [Substring: String]) -> [String] {
        let words = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber && !$0.unicodeScalars.contains { (0x0C80...0x0CFF).contains($0.value) } })
        return words.compactMap { word in
            let key = cache[word] ?? {
                let made = phoneticKey(String(word))
                cache[word] = made
                return made
            }()
            return key.isEmpty ? nil : key
        }
    }

    /// Text prepared for fast searching: its UTF-8 bytes, starting with a space so a search can
    /// ask for a word that begins with something (" yes") as cheaply as for text inside a word.
    struct SearchText: Sendable {
        private let bytes: [UInt8]

        init(_ text: String) { bytes = Array((" " + text).utf8) }

        func contains(_ needle: String) -> Bool {
            let pattern = Array(needle.utf8)
            guard !pattern.isEmpty else { return true }
            guard pattern.count <= bytes.count else { return false }
            return bytes.withUnsafeBytes { haystack in
                pattern.withUnsafeBytes { wanted in
                    memmem(haystack.baseAddress, haystack.count, wanted.baseAddress, wanted.count) != nil
                }
            }
        }

        /// True when a word in the text starts with `prefix`.
        func containsWord(startingWith prefix: String) -> Bool { contains(" " + prefix) }
    }

    /// Everything searchable about one song, worked out once so each keystroke is cheap.
    struct Entry: Sendable {
        fileprivate let plainAll: SearchText
        fileprivate let phoneticAll: SearchText
        fileprivate let consonantAll: SearchText
        fileprivate let plainHeading: SearchText   // title, number and scale: what a number search may match
        fileprivate let phoneticHeading: SearchText
        fileprivate let number: String
    }

    /// Where one search word was found in a song; a higher value is a better place.
    enum Hit: Int, Comparable {
        case none = 0, body, heading, number
        static func < (lhs: Hit, rhs: Hit) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Prepares a song for searching: its heading (title, number, scale or meter) and its lyrics.
    static func entry(heading: String, number: String, body: String) -> Entry {
        var cache: [Substring: String] = [:]
        return entry(heading: heading, number: number, body: body, cache: &cache)
    }

    /// `entry(heading:number:body:)` sharing `cache` across many songs, which mostly use the same words.
    static func entry(heading: String, number: String, body: String, cache: inout [Substring: String]) -> Entry {
        let headingKeys = phoneticWordList(heading, cache: &cache)
        let allKeys = headingKeys + phoneticWordList(body, cache: &cache)
        return Entry(
            plainAll: SearchText(plain(heading + "\n" + body)),
            phoneticAll: SearchText(allKeys.joined(separator: " ")),
            consonantAll: SearchText(allKeys.map(consonantKey).joined(separator: " ")),
            plainHeading: SearchText(plain(heading)),
            phoneticHeading: SearchText(headingKeys.joined(separator: " ")),
            number: plain(number)
        )
    }

    private static func entry(for song: CarolSong) -> Entry {
        let parts = CarolBilingual.split(song.lyrics)
        let heading = [song.title, song.songNumber ?? "", song.scale].joined(separator: " ")
        return entry(heading: heading, number: song.songNumber ?? "", body: parts.kannada + "\n" + (parts.english ?? ""))
    }

    /// The words of `query`, cleaned the same way the songs are.
    static func tokens(_ query: String) -> [String] {
        plain(query).split(separator: " ").map(String.init)
    }

    /// A sound key this long may be found inside a longer (compound) word; a shorter one has to
    /// start a word, so "me" does not match every word that has "me" in it.
    private static let insideWordKeyLength = 4

    /// Where `token`, one cleaned word, is found in `entry`: as typed, by sound, or by its consonants.
    static func hit(_ token: String, in entry: Entry) -> Hit {
        if token.allSatisfy({ $0.isNumber }) {
            // A number looks at the song number and title only, never the verse numbers in lyrics.
            if entry.number == token { return .number }
            return entry.number.hasPrefix(token) || entry.plainHeading.contains(token) ? .heading : .none
        }
        let key = phoneticKey(token)
        func found(in text: CarolSearch.SearchText, plainText: CarolSearch.SearchText) -> Bool {
            if token.count >= insideWordKeyLength ? plainText.contains(token) : plainText.containsWord(startingWith: token) { return true }
            guard key.count >= 2 else { return false }
            return key.count >= insideWordKeyLength ? text.contains(key) : text.containsWord(startingWith: key)
        }
        if found(in: entry.phoneticHeading, plainText: entry.plainHeading) { return .heading }
        if found(in: entry.phoneticAll, plainText: entry.plainAll) { return .body }
        let consonants = consonantKey(key)
        return consonants.count >= minConsonants && entry.consonantAll.contains(consonants) ? .body : .none
    }

    private static func matchesAll(_ words: [String], in entry: Entry) -> Bool {
        words.allSatisfy { hit($0, in: entry) != .none }
    }

    /// True when every word of `query` is found in the song's title, number, scale or lyrics,
    /// either as typed or by sound across English and Kannada. An empty query matches everything.
    static func matches(song: CarolSong, query: String) -> Bool {
        let words = tokens(query)
        guard !words.isEmpty else { return true }
        return matchesAll(words, in: entry(for: song))
    }

    static func filter(_ songs: [CarolSong], query: String) -> [CarolSong] {
        guard !tokens(query).isEmpty else { return songs }
        return songs.filter { matches(song: $0, query: query) }
    }

    /// The same matching for a plain piece of text, such as a church's name and description.
    static func matches(text: String, query: String) -> Bool {
        let words = tokens(query)
        guard !words.isEmpty else { return true }
        return matchesAll(words, in: entry(heading: text, number: "", body: ""))
    }
}
