import AppKit

/// The cards grid (`CardGrid`): as many columns as fit with cards between
/// `minWidth` and `maxWidth`, stretched to fill the row, and the episode
/// lists of expanded groups under their rows. The controller supplies the
/// grid, whose row heights follow the cards' contents.
@MainActor
final class TransferCardsLayout: NSCollectionViewLayout {
    static let trayKind = "EpisodeTray"

    /// Makes the grid for a column count and card width.
    var makeGrid: ((_ columns: Int, _ cardWidth: CGFloat) -> CardGrid)?
    private(set) var grid = CardGrid()
    private var preparedWidth: CGFloat = 0

    override init() {
        super.init()
        register(EpisodeTrayView.self, forDecorationViewOfKind: Self.trayKind)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Columns and card width for a content width (pure; unit-testable).
    static func columns(for width: CGFloat) -> (count: Int, itemWidth: CGFloat) {
        let spacing = TransferCardMetrics.spacing
        let available = max(width - 2 * spacing, TransferCardMetrics.minWidth)
        var count = max(1, Int(ceil((available + spacing) / (TransferCardMetrics.maxWidth + spacing))))
        var itemWidth = (available - CGFloat(count - 1) * spacing) / CGFloat(count)
        while count > 1, itemWidth < TransferCardMetrics.minWidth {
            count -= 1
            itemWidth = (available - CGFloat(count - 1) * spacing) / CGFloat(count)
        }
        return (count, floor(itemWidth))
    }

    /// The width the layout is prepared for (the scroll view's visible width).
    private var contentWidth: CGFloat {
        guard let collectionView else { return 0 }
        return collectionView.enclosingScrollView?.contentView.bounds.width ?? collectionView.bounds.width
    }

    override func prepare() {
        super.prepare()
        preparedWidth = contentWidth
        let columns = Self.columns(for: preparedWidth)
        grid = makeGrid?(columns.count, columns.itemWidth) ?? CardGrid()
    }

    override var collectionViewContentSize: NSSize {
        NSSize(width: preparedWidth, height: grid.height)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        newBounds.width != preparedWidth
    }

    override func layoutAttributesForElements(in rect: NSRect) -> [NSCollectionViewLayoutAttributes] {
        let items = grid.indexes(from: rect.minY, to: rect.maxY).compactMap { layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) }
        let trays = grid.trays.filter { $0.frame.insetBy(dx: 0, dy: -TransferCardMetrics.spacing).intersects(rect) }.map(attributes)
        return items + trays
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        guard grid.frames.indices.contains(indexPath.item) else { return nil }
        let attributes = NSCollectionViewLayoutAttributes(forItemWith: indexPath)
        attributes.frame = grid.frames[indexPath.item]
        return attributes
    }

    override func layoutAttributesForDecorationView(
        ofKind elementKind: NSCollectionView.DecorationElementKind, at indexPath: IndexPath
    ) -> NSCollectionViewLayoutAttributes? {
        grid.trays.first { $0.groupIndex == indexPath.item }.map(attributes)
    }

    private func attributes(_ tray: CardGrid.Tray) -> NSCollectionViewLayoutAttributes {
        let attributes = EpisodeTrayAttributes(forDecorationViewOfKind: Self.trayKind, with: IndexPath(item: tray.groupIndex, section: 0))
        // The pointer rises into the gap above the panel.
        var frame = tray.frame
        frame.origin.y -= EpisodeTrayView.pointerHeight
        frame.size.height += EpisodeTrayView.pointerHeight
        attributes.frame = frame
        attributes.pointerX = tray.pointerX - frame.minX
        attributes.zIndex = -1
        return attributes
    }
}
