import AppKit

/// One progress bar: a card's, an episode's, or a group's part per episode.
struct CardProgress: Equatable {
    var fraction = 0.0
    /// Nil uses the accent color.
    var tint: NSColor?
    var isDimmed = false

    /// Draws the track and the filled part.
    @MainActor
    func draw(in rect: CGRect) {
        let radius = rect.height / 2
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        let fraction = min(max(fraction, 0), 1)
        guard fraction > 0 else { return }
        let filled = CGRect(x: rect.minX, y: rect.minY, width: max(rect.width * fraction, rect.height), height: rect.height)
        let tint = tint ?? .controlAccentColor
        (isDimmed ? tint.withAlphaComponent(0.45) : tint).setFill()
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }
}
