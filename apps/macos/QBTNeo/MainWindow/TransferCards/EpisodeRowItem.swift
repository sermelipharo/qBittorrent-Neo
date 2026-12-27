import AppKit

/// A reusable cards-view item hosting one `EpisodeRowView`.
@MainActor
final class EpisodeRowItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("EpisodeRow")

    var row: EpisodeRowView {
        // `loadView` always installs a row view.
        view as? EpisodeRowView ?? EpisodeRowView()
    }

    override func loadView() {
        view = EpisodeRowView(frame: .zero)
    }

    override var isSelected: Bool {
        didSet { row.isSelected = isSelected }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        row.isMenuTarget = false
    }
}
