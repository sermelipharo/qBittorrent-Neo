import Foundation

/// One element of the cards view.
enum CardEntry: Equatable, Sendable {
    case torrent(String)
    case group(EpisodeGroup, isExpanded: Bool)
    /// A row of an expanded group's list; follows its group.
    case episode(EpisodeGroup.Member, row: Int, group: String)

    /// The torrents the element stands for.
    var ids: [String] {
        switch self {
        case .torrent(let id): [id]
        case .group(let group, _): group.ids
        case .episode(let member, _, _): [member.id]
        }
    }

    /// Identifies a card for its cached height; nil for a list row.
    var cardID: String? {
        switch self {
        case .torrent(let id): id
        case .group(let group, _): group.key
        case .episode: nil
        }
    }

    var isEpisode: Bool { cardID == nil }
}
