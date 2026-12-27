import AppKit

/// Contents of episode groups: the season's card sums up its episodes, and
/// each episode of an open group has a row.
extension TransferCardBuilder {
    func layoutInput(_ group: EpisodeGroup, items: [TorrentItem]) -> TransferCardLayoutInput {
        let category = items.first?.category ?? ""
        let sharesCategory = items.allSatisfy { $0.category == category }
        let tags = (items.first?.tags ?? []).filter { tag in items.allSatisfy { $0.tags.contains(tag) } }
        return TransferCardLayoutInput(
            title: group.title, chips: names.showsCardTags ? group.chips : Array(group.chips.prefix { $0.category == .seasonEpisode }),
            labels: labels(category: sharesCategory ? category : "", tags: tags),
            hasActivity: items.contains { $0.dlSpeed > 0 || $0.upSpeed > 0 || Self.showsETA($0) }, isGroup: true
        )
    }

    /// `items` are the group's torrents by episode.
    func content(_ group: EpisodeGroup, isExpanded: Bool, items: [TorrentItem]) -> TransferCardContent {
        var content = TransferCardContent()
        guard let first = items.first, let shown = items.min(by: { Self.rank($0.state) < Self.rank($1.state) }) else { return content }
        let input = layoutInput(group, items: items)
        content.title = input.title
        content.name = group.title + " · " + group.chips.prefix { $0.category == .seasonEpisode }.map(\.text).joined(separator: " ")
        content.kind = names.contentKind(name: first.name, category: first.category)
        content.chips = input.chips
        content.labels = input.labels
        content.hasCategory = !first.category.isEmpty && items.allSatisfy { $0.category == first.category }
        content.isExpanded = isExpanded
        content.stateSymbol = shown.state.systemImage
        content.stateColor = shown.state.nsColor
        content.statusText = Self.statusText(shown.state, items: items)
        content.statusTextColor = gui.stateColorScope.colorsText(of: .status) ? shown.state.cardTextNSColor : nil
        let size = items.reduce(0) { $0 + $1.size }
        let done = items.reduce(0.0) { $0 + $1.progress * Double($1.size) }
        content.bar = bar(shown)
        content.bar.fraction = items.allSatisfy { $0.progress >= 1 } ? 1 : size > 0 ? min(done / Double(size), 0.999) : 0
        content.episodeBars = items.map(bar)
        content.percentText = ValueFormatter.progress(content.bar.fraction)
        content.sizeText = Self.sizeText(completed: items.reduce(0) { $0 + ($1.progress >= 1 ? $1.size : $1.completed) }, size: size)
        content.shortSizeText = UnitFormatter.size(size)
        let download = items.reduce(0) { $0 + $1.dlSpeed }
        let upload = items.reduce(0) { $0 + $1.upSpeed }
        if download > 0 { content.downloadText = "↓ " + UnitFormatter.speed(download) }
        if upload > 0 { content.uploadText = "↑ " + UnitFormatter.speed(upload) }
        // The last of the episodes that are downloading now.
        if let eta = items.filter(Self.showsETA).map(\.eta).max() { content.etaText = Self.etaText(eta) }
        return content
    }

    func content(_ member: EpisodeGroup.Member, row: Int, labelWidth: CGFloat, item: TorrentItem) -> EpisodeRowContent {
        var content = EpisodeRowContent()
        content.label = member.label
        content.labelWidth = labelWidth
        content.name = item.name
        content.isStriped = !row.isMultiple(of: 2)
        content.stateSymbol = item.state.systemImage
        content.stateColor = item.state.nsColor
        content.statusText = item.statusText
        content.statusTextColor = gui.stateColorScope.colorsText(of: .status) ? item.state.cardTextNSColor : nil
        content.bar = bar(item)
        content.percentText = ValueFormatter.progress(item.progress)
        content.sizeText = Self.sizeText(completed: item.progress >= 1 ? item.size : item.completed, size: item.size)
        content.speedText = [item.dlSpeed > 0 ? "↓ " + UnitFormatter.speed(item.dlSpeed) : "", item.upSpeed > 0 ? "↑ " + UnitFormatter.speed(item.upSpeed) : ""]
            .filter { !$0.isEmpty }.joined(separator: "   ")
        return content
    }

    /// Width of the widest episode label of a group's rows.
    static func labelWidth(_ group: EpisodeGroup) -> CGFloat {
        let longest = group.members.map(\.label).max { $0.count < $1.count } ?? ""
        return ceil((longest as NSString).size(withAttributes: [.font: TransferCardMetrics.statusFont]).width) + 2
    }

    /// "Seeding", or "Downloading 1 of 6" when only some episodes are in that state.
    private static func statusText(_ state: TorrentState, items: [TorrentItem]) -> String {
        let text = state.statusText
        let count = items.count { $0.state.statusText == text }
        guard count < items.count, !text.isEmpty else { return text }
        return String(localized: "cards.group.status", defaultValue: "\(text) \(count) of \(items.count)",
                      comment: "Card of a season: a state, the number of episodes in it, the number of all episodes")
    }

    /// The state a group shows is its episodes' first in this order: problems, then work in progress, then waiting, then done.
    private static func rank(_ state: TorrentState) -> Int {
        switch state {
        case .error, .missingFiles: 0
        case .downloading, .forcedDownloading: 1
        case .downloadingMetadata, .forcedDownloadingMetadata: 2
        case .checkingDownloading, .checkingUploading, .checkingResumeData, .moving: 3
        case .stalledDownloading: 4
        case .queuedDownloading: 5
        case .stoppedDownloading: 6
        case .uploading, .forcedUploading: 7
        case .stalledUploading: 8
        case .queuedUploading: 9
        case .stoppedUploading: 10
        case .unknown: 11
        }
    }
}
