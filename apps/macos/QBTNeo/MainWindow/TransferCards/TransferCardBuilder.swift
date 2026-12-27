import AppKit

/// Builds a card's content from a torrent: the parsed title, kind and tags
/// (`TorrentNamesModel`, cached per name), category and tags, state,
/// progress, sizes, ratio, speeds and ETA. Runs only for realized cards;
/// `layoutInput` is the cheap part that decides a card's height.
@MainActor
struct TransferCardBuilder {
    let gui: GUIPreferences
    let labels: LabelAppearanceStore
    let names: TorrentNamesModel

    func content(_ item: TorrentItem) -> TransferCardContent {
        var content = TransferCardContent()
        let input = layoutInput(item)
        content.title = input.title
        content.name = item.name
        content.kind = names.contentKind(name: item.name, category: item.category)
        content.chips = input.chips
        content.labels = input.labels
        content.hasCategory = !item.category.isEmpty
        content.stateSymbol = item.state.systemImage
        content.stateColor = item.state.nsColor
        content.statusText = item.statusText
        content.statusTextColor = gui.stateColorScope.colorsText(of: .status) ? item.state.cardTextNSColor : nil
        content.bar = bar(item)
        content.percentText = ValueFormatter.progress(item.progress)
        content.sizeText = Self.sizeText(completed: item.progress >= 1 ? item.size : item.completed, size: item.size)
        if item.dlSpeed > 0 { content.downloadText = "↓ " + UnitFormatter.speed(item.dlSpeed) }
        if item.upSpeed > 0 { content.uploadText = "↑ " + UnitFormatter.speed(item.upSpeed) }
        if Self.showsETA(item) { content.etaText = Self.etaText(item.eta) }
        content.ratioText = String(localized: "cards.ratio", defaultValue: "Ratio \(ValueFormatter.ratio(item.ratio))",
                                   comment: "Card: share ratio of a finished torrent")
        return content
    }

    func bar(_ item: TorrentItem) -> CardProgress {
        CardProgress(fraction: item.progress, tint: gui.stateColorScope.colorsProgressBar ? item.state.nsColor : nil, isDimmed: item.state.dimsProgressBar)
    }

    static func sizeText(completed: Int64, size: Int64) -> String {
        guard completed < size else { return UnitFormatter.size(size) }
        return String(localized: "cards.sizeOf", defaultValue: "\(UnitFormatter.size(completed)) of \(UnitFormatter.size(size))",
                      comment: "Card: downloaded of total size")
    }

    static func etaText(_ eta: Int64) -> String {
        String(localized: "cards.eta", defaultValue: "\(DurationFormatter.eta(eta)) left", comment: "Card: estimated time left")
    }

    /// An ETA is shown while downloading with a known, finite estimate.
    static func showsETA(_ item: TorrentItem) -> Bool {
        !item.isFinished && item.progress < 1 && item.eta >= 0 && item.eta < DurationFormatter.maxETA && item.dlSpeed > 0
    }

    /// What decides a card's height: the title, the name's tags, the category
    /// and tags, and whether speeds or an ETA need the second status line.
    func layoutInput(_ item: TorrentItem) -> TransferCardLayoutInput {
        let parsed = names.parsed(item.name)
        var result = TransferCardLayoutInput(title: parsed?.title ?? item.name, chips: names.showsCardTags ? parsed?.chips ?? [] : [],
                                             hasActivity: item.dlSpeed > 0 || item.upSpeed > 0 || Self.showsETA(item))
        result.labels = labels(category: item.category, tags: item.tags)
        return result
    }

    func labels(category: String, tags: [String]) -> [TableCellContent.Label] {
        var result: [TableCellContent.Label] = []
        if !category.isEmpty {
            let appearance = labels.category(category)
            result.append(TableCellContent.Label(name: category, symbol: appearance.resolvedSymbol(.category),
                                                 color: appearance.resolvedNSColor(.category)))
        }
        for tag in tags {
            let appearance = labels.tag(tag)
            result.append(TableCellContent.Label(name: tag, symbol: appearance.resolvedSymbol(.tag), color: appearance.resolvedNSColor(.tag)))
        }
        return result
    }
}
