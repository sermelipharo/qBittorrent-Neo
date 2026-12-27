import AppKit

/// What one card shows. Cards compare it with what they show and skip
/// identical updates, so refreshing an unchanged card costs nothing.
struct TransferCardContent: Equatable {
    var title = ""
    /// The full torrent name (tooltip and VoiceOver).
    var name = ""
    var kind = ContentKind.other
    var chips: [NameChip] = []
    /// Category, then tags, with their icons and colors (shown as tags after the name's).
    var labels: [TableCellContent.Label] = []
    /// Whether `labels` starts with the category.
    var hasCategory = false
    /// Drawn large in the top-right corner, always in the state color.
    var stateSymbol = ""
    var stateColor: NSColor = .secondaryLabelColor
    var statusText = ""
    /// Nil uses the label color (the "Color by state" setting decides).
    var statusTextColor: NSColor?
    var bar = CardProgress()
    /// A group's episodes, each with its part of the bar (empty for a torrent).
    var episodeBars: [CardProgress] = []
    /// Nil for a torrent; else whether the group's episode list is open.
    var isExpanded: Bool?
    var percentText = ""
    var sizeText = ""
    /// Replaces `sizeText` when the status does not fit beside it (a group's).
    var shortSizeText = ""
    var downloadText = ""
    var uploadText = ""
    /// Before the size on the status line.
    var ratioText = ""
    /// While downloading, after the speeds.
    var etaText = ""

    var isGroup: Bool { isExpanded != nil }

    /// The cards drawn behind a collapsed group's card.
    var cardsBehind: Int { isExpanded == false ? EpisodeGroup.cardsBehind(episodes: episodeBars.count) : 0 }

    /// Speeds or an ETA to show: the card has a second status line.
    var hasActivity: Bool { !downloadText.isEmpty || !uploadText.isEmpty || !etaText.isEmpty }
}
