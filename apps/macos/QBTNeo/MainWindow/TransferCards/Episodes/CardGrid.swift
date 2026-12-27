import CoreGraphics

/// Where the elements of the cards view are: rows of equally wide cards, and
/// under a row with an expanded group that group's episode list, as wide as
/// the grid.
struct CardGrid: Equatable, Sendable {
    /// An expanded group's panel: its outline without the pointer, and the pointer's x.
    struct Tray: Equatable, Sendable {
        let groupIndex: Int
        let frame: CGRect
        let pointerX: CGFloat
    }

    enum Direction { case left, right, up, down }

    struct Metrics: Sendable {
        var spacing: CGFloat
        /// How far each card behind a collapsed group's card reaches below the one in front, inside the group's frame.
        var stackStep: CGFloat
        var trayInset: CGFloat
        var episodeHeight: CGFloat
    }

    private(set) var frames: [CGRect] = []
    private(set) var trays: [Tray] = []
    private(set) var height: CGFloat = 0
    /// Element indexes side by side, from top to bottom: a row of cards or one episode.
    private(set) var bands: [[Int]] = []

    init() {}

    init(entries: [CardEntry], columns: Int, cardWidth: CGFloat, rowHeights: [CGFloat], metrics: Metrics) {
        let columns = max(columns, 1)
        let spacing = metrics.spacing
        let width = CGFloat(columns) * cardWidth + CGFloat(columns - 1) * spacing
        frames = Array(repeating: .zero, count: entries.count)
        let cards = entries.indices.filter { !entries[$0].isEpisode }
        var y = spacing
        for (row, start) in stride(from: 0, to: cards.count, by: columns).enumerated() {
            let band = Array(cards[start..<min(start + columns, cards.count)])
            let rowHeight = row < rowHeights.count ? rowHeights[row] : 0
            for (column, index) in band.enumerated() {
                var frame = CGRect(x: spacing + CGFloat(column) * (cardWidth + spacing), y: y, width: cardWidth, height: rowHeight)
                if case .group(let group, false) = entries[index] {
                    frame.size.height += CGFloat(EpisodeGroup.cardsBehind(episodes: group.members.count)) * metrics.stackStep
                }
                frames[index] = frame
            }
            bands.append(band)
            y += rowHeight + spacing
            for index in band {
                guard case .group(let group, true) = entries[index] else { continue }
                let inset = metrics.trayInset
                let tray = CGRect(x: spacing, y: y, width: width, height: CGFloat(group.members.count) * metrics.episodeHeight + 2 * inset)
                trays.append(Tray(groupIndex: index, frame: tray, pointerX: frames[index].midX))
                for row in group.members.indices {
                    frames[index + 1 + row] = CGRect(x: tray.minX + inset, y: tray.minY + inset + CGFloat(row) * metrics.episodeHeight,
                                                     width: tray.width - 2 * inset, height: metrics.episodeHeight)
                    bands.append([index + 1 + row])
                }
                y += tray.height + spacing
            }
        }
        height = cards.isEmpty ? 0 : y
    }

    /// The elements that may intersect the vertical span (whole bands).
    func indexes(from minY: CGFloat, to maxY: CGFloat) -> [Int] {
        // Bands are ordered by their top edge; a band can reach into the gap below it, never past the next band.
        var low = 0
        var high = bands.count
        while low < high {
            let middle = (low + high) / 2
            if (bands[middle].map { frames[$0].maxY }.max() ?? 0) < minY { low = middle + 1 } else { high = middle }
        }
        return bands[low...].prefix { frames[$0[0]].minY <= maxY }.flatMap(\.self)
    }

    /// The element an arrow key moves to. Left and right go through the
    /// cards (from an episode, left goes to its group); up and down go to
    /// the nearest element of the next band.
    func index(_ direction: Direction, from index: Int, entries: [CardEntry]) -> Int? {
        guard entries.indices.contains(index), let band = bands.firstIndex(where: { $0.contains(index) }) else { return nil }
        switch direction {
        case .left:
            return entries[..<index].lastIndex { !$0.isEpisode }
        case .right:
            return entries[index].isEpisode ? nil : entries[(index + 1)...].firstIndex { !$0.isEpisode }
        case .up, .down:
            let next = direction == .up ? band - 1 : band + 1
            guard bands.indices.contains(next) else { return nil }
            var x = frames[index].midX
            if case .episode(_, let row, _) = entries[index] { x = frames[index - row - 1].midX }
            return bands[next].min { abs(frames[$0].midX - x) < abs(frames[$1].midX - x) }
        }
    }
}
