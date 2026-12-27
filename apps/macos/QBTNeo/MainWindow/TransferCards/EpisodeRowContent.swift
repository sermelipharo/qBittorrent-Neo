import AppKit

/// What one row of an expanded group's list shows.
struct EpisodeRowContent: Equatable {
    /// "E05".
    var label = ""
    /// Width of the list's widest label, so the bars line up.
    var labelWidth: CGFloat = 0
    /// The full torrent name (tooltip and VoiceOver).
    var name = ""
    var isStriped = false
    var stateSymbol = ""
    var stateColor: NSColor = .secondaryLabelColor
    var statusText = ""
    /// Nil uses the label color.
    var statusTextColor: NSColor?
    var bar = CardProgress()
    var percentText = ""
    var speedText = ""
    var sizeText = ""
}
