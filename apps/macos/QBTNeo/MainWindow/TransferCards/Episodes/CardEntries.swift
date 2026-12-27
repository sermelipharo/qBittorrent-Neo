import Foundation

/// The elements of the cards view in order, and how selected elements map to
/// selected torrents. A group stands for all its episodes; its card is at the
/// place of its first episode in the list.
struct CardEntries: Equatable, Sendable {
    let entries: [CardEntry]
    /// The torrent's own card or row, else its collapsed group's card.
    private let indexByID: [String: Int]
    /// The group card of each grouped torrent.
    private let groupIndexByID: [String: Int]

    init(ids: [String] = [], tags: [String: EpisodeTag] = [:], expanded: Set<String> = []) {
        var tagged: [String: [(id: String, tag: EpisodeTag)]] = [:]
        for id in ids {
            if let tag = tags[id] { tagged[tag.key, default: []].append((id, tag)) }
        }
        let groups = tagged.compactMapValues(EpisodeGroup.init)
        var entries: [CardEntry] = []
        entries.reserveCapacity(ids.count)
        var placed = Set<String>()
        for id in ids {
            guard let key = tags[id]?.key, let group = groups[key] else {
                entries.append(.torrent(id))
                continue
            }
            guard placed.insert(key).inserted else { continue }
            let isExpanded = expanded.contains(key)
            entries.append(.group(group, isExpanded: isExpanded))
            guard isExpanded else { continue }
            for (row, member) in group.members.enumerated() { entries.append(.episode(member, row: row, group: key)) }
        }
        self.entries = entries

        var indexByID: [String: Int] = [:]
        var groupIndexByID: [String: Int] = [:]
        for (index, entry) in entries.enumerated() {
            for id in entry.ids { indexByID[id] = index }
            if case .group(let group, _) = entry {
                for id in group.ids { groupIndexByID[id] = index }
            }
        }
        self.indexByID = indexByID
        self.groupIndexByID = groupIndexByID
    }

    func index(of id: String) -> Int? { indexByID[id] }

    /// Every element that shows the torrent: its card or row, and its group's card.
    func indexes(showing id: String) -> [Int] {
        [indexByID[id], groupIndexByID[id]].compactMap(\.self)
    }

    /// Whether both have the same kinds of elements in the same places (only contents differ).
    func hasSameShape(as other: Self) -> Bool {
        entries.count == other.entries.count && zip(entries, other.entries).allSatisfy { $0.isEpisode == $1.isEpisode }
    }

    // MARK: Selection

    /// The elements to highlight: a group's card once all its episodes are selected.
    func indexes(selecting ids: Set<String>) -> Set<Int> {
        guard !ids.isEmpty else { return [] }
        var result = Set<Int>()
        for id in ids {
            guard let index = indexByID[id] else { continue }
            if case .group = entries[index] {} else { result.insert(index) }
            if let group = groupIndexByID[id], !result.contains(group), entries[group].ids.allSatisfy(ids.contains) { result.insert(group) }
        }
        return result
    }

    /// Collapsed groups with some, but not all, episodes selected.
    func partlySelectedCollapsedGroups(_ ids: Set<String>) -> Set<String> {
        var result = Set<String>()
        for id in ids {
            guard let index = groupIndexByID[id], case .group(let group, false) = entries[index], !result.contains(group.key),
                  !group.ids.allSatisfy(ids.contains) else { continue }
            result.insert(group.key)
        }
        return result
    }

    /// The torrents selected by `indexes`, given the selection before the click or key.
    ///
    /// An expanded group's card and rows are separate elements, so the last
    /// change decides: taking one row out of a fully selected group keeps the
    /// other rows, taking the card out deselects the group.
    func ids(selectedAt indexes: Set<Int>, previous: Set<String>) -> Set<String> {
        var result = Set<String>()
        for index in indexes.sorted() where index < entries.count {
            switch entries[index] {
            case .torrent(let id):
                result.insert(id)
            case .group(let group, false):
                result.formUnion(group.ids)
            case .group(let group, true):
                let rows = (index + 1)...(index + group.members.count)
                let selectedRows = rows.count { indexes.contains($0) }
                let wasFull = group.ids.allSatisfy(previous.contains)
                if !wasFull || selectedRows == 0 || selectedRows == rows.count { result.formUnion(group.ids) }
            case .episode(let member, let row, _):
                let card = index - row - 1
                let ids = entries[card].ids
                let isFull = (0..<ids.count).allSatisfy { indexes.contains(card + 1 + $0) }
                let cardWasDeselected = !indexes.contains(card) && isFull && ids.allSatisfy(previous.contains)
                if !cardWasDeselected { result.insert(member.id) }
            }
        }
        return result
    }
}
