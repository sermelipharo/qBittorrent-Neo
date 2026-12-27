import AppKit

/// One episode of an expanded group: state symbol, episode, progress bar,
/// status, speeds and size on a line. The stripes and the selection keep the
/// panel's inset on every side, with corners concentric to it. In a narrow
/// window the speeds give way first, then the size.
@MainActor
final class EpisodeRowView: CardElementView {
    var content = EpisodeRowContent() {
        didSet {
            guard content != oldValue else { return }
            if content.name != oldValue.name { toolTip = content.name }
            needsDisplay = true
        }
    }

    private static let gap: CGFloat = 10
    private static let symbolBox: CGFloat = 14
    private static let statusWidth: CGFloat = 92
    private static let speedWidth: CGFloat = 160
    private static let sizeWidth: CGFloat = 132
    private static let minBarWidth: CGFloat = 100

    override func draw(_ dirtyRect: NSRect) {
        drawBackground()
        let metrics = TransferCardMetrics.self
        let midY = bounds.midY
        var minX = metrics.padding
        var maxX = bounds.width - metrics.padding
        drawSymbol(content.stateSymbol, color: content.stateColor, pointSize: Self.symbolBox - 1, weight: .regular, box: Self.symbolBox,
                   center: CGPoint(x: minX + Self.symbolBox / 2, y: midY))
        minX += Self.symbolBox + Self.gap
        drawText(content.label, attributes: statusAttributes(nil), x: minX, width: content.labelWidth)
        minX += content.labelWidth + Self.gap

        let flexible = maxX - minX - Self.minBarWidth - Self.statusWidth - Self.gap
        let showsSize = flexible >= Self.sizeWidth + Self.gap
        let showsSpeed = flexible >= Self.sizeWidth + Self.speedWidth + 2 * Self.gap
        if showsSize {
            drawText(content.sizeText, attributes: infoAttributes(.secondaryLabelColor), x: maxX - Self.sizeWidth, width: Self.sizeWidth, isTrailing: true)
            maxX -= Self.sizeWidth + Self.gap
        }
        if showsSpeed {
            drawText(content.speedText, attributes: infoAttributes(.secondaryLabelColor), x: maxX - Self.speedWidth, width: Self.speedWidth,
                     isTrailing: true)
            maxX -= Self.speedWidth + Self.gap
        }
        maxX -= Self.statusWidth
        drawText(content.statusText, attributes: statusAttributes(content.statusTextColor), x: maxX, width: Self.statusWidth)
        maxX -= Self.gap
        guard maxX > minX else { return }
        content.bar.draw(in: CGRect(x: minX, y: midY - metrics.progressHeight / 2, width: maxX - minX, height: metrics.progressHeight))
    }

    private func drawBackground() {
        let radius = TransferCardMetrics.cornerRadius - TransferCardMetrics.trayInset
        let path = NSBezierPath(continuousRect: bounds, radius: radius)
        if isSelected {
            let accent = isEmphasized ? NSColor.selectedContentBackgroundColor : NSColor.unemphasizedSelectedContentBackgroundColor
            accent.withAlphaComponent(isEmphasized ? 0.22 : 0.6).setFill()
            path.fill()
        } else if content.isStriped {
            NSColor.quaternarySystemFill.setFill()
            path.fill()
        }
        if isMenuTarget {
            let ring = NSBezierPath(continuousRect: bounds.insetBy(dx: 1, dy: 1), radius: radius)
            ring.lineWidth = 2
            NSColor.keyboardFocusIndicatorColor.setStroke()
            ring.stroke()
        }
    }

    private func drawText(_ text: String, attributes: [NSAttributedString.Key: Any], x: CGFloat, width: CGFloat, isTrailing: Bool = false) {
        guard !text.isEmpty, width > 0 else { return }
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        let height = ceil(size.height)
        let used = min(ceil(size.width), width)
        string.draw(with: CGRect(x: isTrailing ? x + width - used : x, y: (bounds.height - height) / 2, width: used, height: height),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    override func accessibilityLabel() -> String? {
        [content.label, content.statusText, content.bar.fraction < 1 ? content.percentText : "", content.speedText, content.sizeText]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    override func accessibilityHelp() -> String? { content.name }
}
