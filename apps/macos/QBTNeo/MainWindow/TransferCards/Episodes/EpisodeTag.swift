import Foundation

/// What decides whether a torrent is one episode of a season released
/// separately, and which other torrents belong with it: the parsed title and
/// season and every other tag of the name (resolution, source, codec, audio,
/// languages, release group …). Season packs and names without an episode
/// number have none.
struct EpisodeTag: Equatable, Sendable {
    /// Equal for the episodes of one season of one release.
    let key: String
    let title: String
    let season: Int?
    let episodes: ClosedRange<Int>
    /// The name's tags without the season and episode.
    let chips: [NameChip]

    /// A torrent with more consecutive episodes than this is a pack.
    private static let maxEpisodes = 3
    /// Tags that a corrected episode has and the others don't.
    private static let corrections: Set<String> = ["REPACK", "PROPER", "RERIP"]

    init?(_ parsed: ParsedName) {
        var season: Int?
        var episodes: ClosedRange<Int>?
        for chip in parsed.chips where chip.category == .seasonEpisode {
            guard let part = Self.part(chip.text) else { return nil }
            if let value = part.season {
                guard season == nil || season == value else { return nil }
                season = value
            }
            if let value = part.episodes {
                guard episodes == nil || episodes == value else { return nil }
                episodes = value
            }
        }
        guard let episodes, episodes.count <= Self.maxEpisodes, !parsed.title.isEmpty else { return nil }
        self.season = season
        self.episodes = episodes
        title = parsed.title
        chips = parsed.chips.filter { $0.category != .seasonEpisode && !Self.isCorrection($0) }
        let tags = Set(chips.map { "\($0.category.rawValue)=\($0.text.lowercased())" }).sorted()
        key = ([parsed.title.lowercased(), season.map(String.init) ?? "-"] + tags).joined(separator: "\u{1F}")
    }

    private static func isCorrection(_ chip: NameChip) -> Bool {
        chip.category == .other && corrections.contains(chip.text.uppercased().trimmingCharacters(in: .decimalDigits))
    }

    /// The season and episodes of one tag ("S01E05", "S01E05–E06", "S01",
    /// "E05", "E5/12", "E1–3"); nil for anything else ("S01–S03", "Complete").
    private static func part(_ text: String) -> (season: Int?, episodes: ClosedRange<Int>?)? {
        guard let match = text.wholeMatch(of: /(?:S(\d{1,2}))?(?:E(\d{1,4})(?:–E?(\d{1,4}))?(?:\/\d{1,4})?)?/), !text.isEmpty else { return nil }
        let season = match.1.flatMap { Int($0) }
        guard let first = match.2.flatMap({ Int($0) }) else { return (season, nil) }
        let last = match.3.flatMap { Int($0) } ?? first
        return first <= last ? (season, first...last) : nil
    }

    /// "E05", or "E05–E06" for a double episode.
    var label: String { Self.label(episodes) }

    static func label(_ range: ClosedRange<Int>) -> String {
        range.count == 1 ? "E\(padded(range.lowerBound))" : "E\(padded(range.lowerBound))–E\(padded(range.upperBound))"
    }

    static func padded(_ number: Int) -> String {
        number < 10 ? "0\(number)" : String(number)
    }
}
