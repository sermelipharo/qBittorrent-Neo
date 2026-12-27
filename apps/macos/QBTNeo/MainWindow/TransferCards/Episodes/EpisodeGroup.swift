import Foundation

/// Episodes of one season shown as one card.
struct EpisodeGroup: Equatable, Sendable {
    struct Member: Equatable, Sendable {
        let id: String
        /// "E05".
        let label: String
    }

    /// Identifies the group across updates (`EpisodeTag.key`).
    let key: String
    let title: String
    /// The season, the episodes, then the tags the episodes share.
    let chips: [NameChip]
    /// By episode number.
    let members: [Member]

    var ids: [String] { members.map(\.id) }

    /// `tagged` in list order; nil unless there are two different episodes.
    init?(_ tagged: [(id: String, tag: EpisodeTag)]) {
        guard let first = tagged.first, tagged.contains(where: { $0.tag.episodes != first.tag.episodes }) else { return nil }
        let sorted = tagged.enumerated().sorted { lhs, rhs in
            let left = lhs.element.tag.episodes, right = rhs.element.tag.episodes
            return (left.lowerBound, left.upperBound, lhs.offset) < (right.lowerBound, right.upperBound, rhs.offset)
        }.map(\.element)
        key = first.tag.key
        title = first.tag.title
        members = sorted.map { Member(id: $0.id, label: $0.tag.label) }
        var chips: [NameChip] = []
        if let season = first.tag.season {
            chips.append(NameChip(category: .seasonEpisode, text: "S\(EpisodeTag.padded(season))"))
        }
        chips.append(NameChip(category: .seasonEpisode, text: Self.summary(sorted.map(\.tag.episodes))))
        self.chips = chips + first.tag.chips
    }

    /// How many cards show behind a collapsed group's card: together one per
    /// episode, up to three.
    static func cardsBehind(episodes: Int) -> Int {
        min(max(episodes - 1, 0), 2)
    }

    /// "E01–E05, E07" for sorted episodes.
    static func summary(_ episodes: [ClosedRange<Int>]) -> String {
        var runs: [ClosedRange<Int>] = []
        for range in episodes {
            if let last = runs.last, range.lowerBound <= last.upperBound + 1 {
                runs[runs.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
            } else {
                runs.append(range)
            }
        }
        return runs.map(EpisodeTag.label).joined(separator: ", ")
    }
}
