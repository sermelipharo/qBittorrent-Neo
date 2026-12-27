import AppKit

/// The panel behind an expanded group's episodes. The panel and the pointer
/// to the group's card are one outline, filled and stroked once.
@MainActor
final class EpisodeTrayView: NSView, NSCollectionViewElement {
    static let pointerHeight: CGFloat = 9
    private static let pointerWidth: CGFloat = 22

    private var pointerX: CGFloat = 0 {
        didSet { if pointerX != oldValue { needsDisplay = true } }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { needsDisplay = true }
        super.setFrameSize(newSize)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    /// Clicks go to the collection view behind the panel.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func apply(_ layoutAttributes: NSCollectionViewLayoutAttributes) {
        pointerX = (layoutAttributes as? EpisodeTrayAttributes)?.pointerX ?? 0
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = Self.outline(in: bounds.insetBy(dx: 0.5, dy: 0.5), pointerX: pointerX)
        NSColor.quinarySystemFill.setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    /// The rounded panel with a pointer at `pointerX` on its top edge (flipped coordinates), as one outline.
    private static func outline(in rect: CGRect, pointerX: CGFloat) -> NSBezierPath {
        let top = rect.minY + pointerHeight
        let half = pointerWidth / 2
        let body = CGRect(x: rect.minX, y: top, width: rect.width, height: rect.height - pointerHeight)
        let panel = NSBezierPath(continuousRect: body, radius: TransferCardMetrics.cornerRadius)
        // Its base reaches into the panel, so that the union has no seam.
        let base = top + 2
        let pointer = CGMutablePath()
        pointer.move(to: CGPoint(x: pointerX - half - 4, y: base))
        pointer.addLine(to: CGPoint(x: pointerX - half - 4, y: top))
        pointer.addArc(tangent1End: CGPoint(x: pointerX - half, y: top), tangent2End: CGPoint(x: pointerX, y: rect.minY), radius: 3)
        pointer.addArc(tangent1End: CGPoint(x: pointerX, y: rect.minY), tangent2End: CGPoint(x: pointerX + half, y: top), radius: 2)
        pointer.addArc(tangent1End: CGPoint(x: pointerX + half, y: top), tangent2End: CGPoint(x: pointerX + half + 4, y: top), radius: 3)
        pointer.addLine(to: CGPoint(x: pointerX + half + 4, y: top))
        pointer.addLine(to: CGPoint(x: pointerX + half + 4, y: base))
        pointer.closeSubpath()
        return NSBezierPath(cgPath: panel.cgPath.union(pointer))
    }
}
