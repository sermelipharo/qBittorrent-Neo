import AppKit

/// What the cards and the episode rows of the cards view have in common:
/// one self-drawn view without subviews that redraws only when its content,
/// highlight or size changes.
@MainActor
class CardElementView: NSView {
    var isSelected = false {
        didSet { if isSelected != oldValue { needsDisplay = true } }
    }

    /// Selected in the key window's focused cards view (accent color) rather than gray.
    var isEmphasized = false {
        didSet { if isEmphasized != oldValue, isSelected { needsDisplay = true } }
    }

    /// Targeted by an open context menu (an outline like the table's focus ring).
    var isMenuTarget = false {
        didSet { if isMenuTarget != oldValue { needsDisplay = true } }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func setFrameSize(_ newSize: NSSize) {
        // The layer redraws only on request (`.onSetNeedsDisplay`): a new size needs a new drawing.
        if newSize != frame.size { needsDisplay = true }
        super.setFrameSize(newSize)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func isAccessibilitySelected() -> Bool { isSelected }

    static let tailParagraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        return style
    }()

    func infoAttributes(_ color: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: TransferCardMetrics.infoFont, .foregroundColor: color, .paragraphStyle: Self.tailParagraph]
    }

    func statusAttributes(_ color: NSColor?) -> [NSAttributedString.Key: Any] {
        [.font: TransferCardMetrics.statusFont, .foregroundColor: color ?? NSColor.labelColor, .paragraphStyle: Self.tailParagraph]
    }

    /// Draws a symbol of `pointSize`, scaled down to `box`, centered on `center`.
    func drawSymbol(_ name: String, color: NSColor, pointSize: CGFloat, weight: NSFont.Weight, box: CGFloat, center: CGPoint) {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
            .applying(.preferringMonochrome())
        guard !name.isEmpty, let image = SymbolImageCache.image(name)?.withSymbolConfiguration(configuration) else { return }
        let scale = min(box / max(image.size.width, 1), box / max(image.size.height, 1), 1)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        image.draw(in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height))
    }
}
