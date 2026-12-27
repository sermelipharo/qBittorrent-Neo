import AppKit

/// The transfer list as cards (not in qBittorrent): an `NSCollectionView`
/// with reused card views, adaptive columns, the list's selection, sorting,
/// filters and search (all from `TransferListModel`), its context menu,
/// double-click/Return action, Delete, F2 rename, drag to sidebar categories
/// and tags, and drops of .torrent files and links. A sync reconfigures only
/// the realized cards of changed torrents; cards skip identical content.
/// Cards are as tall as their content (`TransferCardHeights`); a sync
/// re-lays out the grid only when a changed torrent's title, tags or
/// activity (speeds or ETA, a second status line) changed.
///
/// Episodes of a season that were released separately share one card
/// ("Group Episodes", `CardEntries`); it opens a list with a row per episode.
/// The model knows only torrents: a group's card selects all its episodes.
@MainActor
final class TransferCardsController: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
    let model: AppModel
    let collectionView = TransferCardsCollectionView()
    let scrollView = NSScrollView()
    private let layout = TransferCardsLayout()
    private let heights = TransferCardHeights()
    private let observations = ObservationTasks()
    private var builder: TransferCardBuilder { TransferCardBuilder(gui: model.gui, labels: model.labels, names: model.names) }

    private var items: [TorrentItem] = []
    private var itemByID: [String: TorrentItem] = [:]
    private var list = CardEntries()
    private var entries: [CardEntry] { list.entries }
    /// Each torrent's episode tag, kept while its name stays the same.
    private var tags: [String: (name: String, tag: EpisodeTag?)] = [:]
    /// Open groups, latest last (saved in the defaults).
    private var expanded: [String] = []
    private var seenRevision = 0
    private var isApplyingSelection = false
    /// The element the last arrow key reached.
    private var moveIndex: Int?

    init(model: AppModel) {
        self.model = model
        super.init()
        configure()
        expanded = model.gui.defaults.stringArray(forKey: GUIPreferenceKey.expandedEpisodeGroups.rawValue) ?? []
        items = model.list.visibleItems
        seenRevision = model.list.rowsRevision
        list = makeEntries()
        collectionView.reloadData()
        applySelection(model.list.selection, scroll: false)
    }

    private func configure() {
        collectionView.identifier = NSUserInterfaceItemIdentifier("TransferCards")
        collectionView.setAccessibilityLabel(String(localized: "Transfers"))
        layout.makeGrid = { [weak self] columns, width in self?.makeGrid(columns: columns, cardWidth: width) ?? CardGrid() }
        collectionView.collectionViewLayout = layout
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.allowsEmptySelection = true
        collectionView.backgroundColors = [.controlBackgroundColor]
        collectionView.register(TransferCardItem.self, forItemWithIdentifier: TransferCardItem.identifier)
        collectionView.register(EpisodeRowItem.self, forItemWithIdentifier: EpisodeRowItem.identifier)
        collectionView.registerForDraggedTypes([.fileURL, .URL, .string])
        collectionView.setDraggingSourceOperationMask(.copy, forLocal: true)
        collectionView.setDraggingSourceOperationMask(.copy, forLocal: false)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.menuProvider = { [weak self] paths in self?.menu(for: paths) }
        collectionView.primaryAction = { [weak self] paths in
            guard let self else { return }
            model.performDoubleClick(ids(paths))
        }
        collectionView.pasteAction = { [weak self] in self?.model.pasteFromClipboard() }
        collectionView.deleteAction = { [weak self] shift in
            guard let self else { return }
            model.requestRemove(model.list.selectedIDs, deleteFiles: shift)
        }
        collectionView.disclosureHandler = { [weak self] path, isButton in self?.toggleGroup(at: path, isButton: isButton) ?? false }
        collectionView.arrowHandler = { [weak self] direction, extends in self?.move(direction, extends: extends) }
        collectionView.keyHandler = { [weak self] event in self?.handleKey(event) ?? false }
        collectionView.onEmphasisChange = { [weak self] emphasized in self?.applyEmphasis(emphasized) }

        scrollView.documentView = collectionView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .controlBackgroundColor
        scrollView.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(clipFrameChanged), name: NSView.frameDidChangeNotification,
                                               object: scrollView.contentView)
    }

    private var laidOutWidth: CGFloat = 0

    @objc private func clipFrameChanged() {
        let width = scrollView.contentView.bounds.width
        guard width != laidOutWidth else { return }
        laidOutWidth = width
        layout.invalidateLayout()
    }

    // MARK: Model observation

    func start() {
        let list = model.list
        let gui = model.gui
        let labels = model.labels
        let names = model.names
        observations.observe({ list.visibleItems }, apply: { [weak self] in self?.applyItems($0) })
        observations.observe({ list.selection }, apply: { [weak self] in self?.applySelection($0, scroll: true) })
        observations.observe({ list.rowsRevision }, apply: { [weak self] in self?.applyRowChanges($0) })
        observations.observe({ gui.groupEpisodes }, apply: { [weak self] _ in self?.regroup() })
        observations.observe({ names.revision }, apply: { [weak self] _ in self?.namesChanged() })
        observations.observe({
            DisplaySettings(scope: gui.stateColorScope, categories: labels.categories, tags: labels.tags)
        }, apply: { [weak self] _ in self?.relayoutAll() })
    }

    func stop() {
        model.list.savedScrollPosition = scrollPosition()
        observations.cancelAll()
    }

    private struct DisplaySettings: Sendable, Equatable {
        var scope: StateColorScope
        var categories: [String: LabelAppearance]
        var tags: [String: LabelAppearance]
    }

    // MARK: Scroll position

    private func scrollPosition() -> TransferScrollPosition? {
        let visible = scrollView.contentView.bounds
        let top = visible.minY + scrollView.contentInsets.top
        let paths = collectionView.indexPathsForVisibleItems().sorted()
        guard let first = paths.first(where: { (layout.layoutAttributesForItem(at: $0)?.frame.maxY ?? 0) > top }),
              entries.indices.contains(first.item), let id = entries[first.item].ids.first, let frame = layout.layoutAttributesForItem(at: first)?.frame
        else { return nil }
        return TransferScrollPosition(topID: id, offset: top - frame.minY, x: 0)
    }

    /// Scrolls the rebuilt view back to where the previous one (list or cards) was.
    func restoreScrollPosition() {
        // Read on the next turn: the list saves its position as it goes away, which can be after this view is made.
        DispatchQueue.main.async { [weak self] in
            guard let self, let saved = model.list.savedScrollPosition else { return }
            model.list.savedScrollPosition = nil
            guard let index = list.index(of: saved.topID) else { return }
            scrollView.layoutSubtreeIfNeeded()
            collectionView.layoutSubtreeIfNeeded()
            guard let frame = layout.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame else { return }
            let clip = scrollView.contentView
            let y = frame.minY + min(saved.offset, frame.height) - scrollView.contentInsets.top
            clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: NSPoint(x: 0, y: y), size: clip.bounds.size)).origin)
            scrollView.reflectScrolledClipView(clip)
        }
    }

    // MARK: Items

    private func makeEntries() -> CardEntries {
        itemByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard model.gui.groupEpisodes else {
            tags = [:]
            return CardEntries(ids: items.map(\.id))
        }
        if tags.count > 2 * items.count { tags = tags.filter { itemByID[$0.key] != nil } }
        var grouping: [String: EpisodeTag] = [:]
        for item in items { grouping[item.id] = tag(of: item) }
        return CardEntries(ids: items.map(\.id), tags: grouping, expanded: Set(expanded))
    }

    private func tag(of item: TorrentItem) -> EpisodeTag? {
        if let known = tags[item.id], known.name == item.name { return known.tag }
        let tag = model.names.parsed(item.name).flatMap(EpisodeTag.init)
        tags[item.id] = (item.name, tag)
        return tag
    }

    private func applyItems(_ next: [TorrentItem]) {
        guard next.count != items.count || zip(next, items).contains(where: { $0 !== $1 }) else { return }
        items = next
        regroup()
    }

    /// Shows the current torrents: rebuilds the elements and reloads what changed.
    private func regroup() {
        let previous = list
        list = makeEntries()
        heights.retain(Set(entries.compactMap(\.cardID)))
        heights.invalidateRows()
        isApplyingSelection = true
        if list.hasSameShape(as: previous) {
            // Same kinds of elements: reconfigure the positions that changed.
            var moved = Set<Int>()
            for (index, pair) in zip(entries, previous.entries).enumerated() where pair.0 != pair.1 {
                if let id = pair.0.cardID { updateHeight(at: index, id: id) }
                moved.insert(index)
            }
            layout.invalidateLayout()
            refresh(moved)
        } else {
            for (index, entry) in entries.enumerated() {
                if case .group(let group, _) = entry { updateHeight(at: index, id: group.key) }
            }
            layout.invalidateLayout()
            collectionView.reloadData()
        }
        isApplyingSelection = false
        applySelection(model.list.selection, scroll: false)
    }

    private func applyRowChanges(_ revision: Int) {
        guard revision != seenRevision else { return }
        defer { seenRevision = revision }
        guard revision == seenRevision + 1 else {
            relayoutAll()
            return
        }
        let changed = model.list.changedIDs
        // A renamed torrent can join or leave a group.
        if model.gui.groupEpisodes, changed.contains(where: { id in
            guard let item = itemByID[id], let known = tags[id], known.name != item.name else { return false }
            return known.tag != tag(of: item)
        }) {
            regroup()
        }
        // A changed name, category or tag, or a torrent starting or stopping transfers, can change a card's height.
        let indexes = Set(changed.flatMap(list.indexes))
        var relayout = false
        for index in indexes {
            guard let id = entries[index].cardID else { continue }
            if updateHeight(at: index, id: id) { relayout = true }
        }
        if relayout { layout.invalidateLayout() }
        refresh(indexes)
    }

    /// Records what decides the card's height; true when that changed.
    @discardableResult
    private func updateHeight(at index: Int, id: String) -> Bool {
        heights.update(id, input: layoutInput(at: index, builder: builder))
    }

    private func layoutInput(at index: Int, builder: TransferCardBuilder) -> TransferCardLayoutInput {
        switch entries[index] {
        case .torrent(let id): itemByID[id].map(builder.layoutInput) ?? TransferCardLayoutInput(title: "", chips: [])
        case .group(let group, _): builder.layoutInput(group, items: members(group))
        case .episode: TransferCardLayoutInput(title: "", chips: [])
        }
    }

    private func members(_ group: EpisodeGroup) -> [TorrentItem] {
        group.members.compactMap { itemByID[$0.id] }
    }

    private func namesChanged() {
        tags = [:]
        heights.removeAll()
        regroup()
        relayoutAll()
    }

    /// Names, labels or their display changed: new heights and contents for every card.
    private func relayoutAll() {
        heights.removeAll()
        layout.invalidateLayout()
        refreshAll()
    }

    private func refreshAll() {
        refresh(nil)
    }

    /// Reconfigures the realized cards at `indexes` (nil: all of them).
    private func refresh(_ indexes: Set<Int>?) {
        if let indexes, indexes.isEmpty { return }
        let builder = builder
        let emphasized = collectionView.isEmphasized
        for path in collectionView.indexPathsForVisibleItems() where indexes?.contains(path.item) ?? true {
            guard let item = collectionView.item(at: path) else { continue }
            configure(item, at: path.item, builder: builder, emphasized: emphasized)
        }
    }

    private func configure(_ item: NSCollectionViewItem, at index: Int, builder: TransferCardBuilder, emphasized: Bool) {
        guard entries.indices.contains(index) else { return }
        (item.view as? CardElementView)?.isEmphasized = emphasized
        switch entries[index] {
        case .torrent(let id):
            guard let card = (item as? TransferCardItem)?.card, let torrent = itemByID[id] else { return }
            card.toggleGroup = nil
            card.content = builder.content(torrent)
        case .group(let group, let isExpanded):
            guard let card = (item as? TransferCardItem)?.card else { return }
            card.toggleGroup = { [weak self] in self?.toggleGroup(group.key) }
            card.content = builder.content(group, isExpanded: isExpanded, items: members(group))
        case .episode(let member, let row, _):
            guard let view = (item as? EpisodeRowItem)?.row, let torrent = itemByID[member.id],
                  case .group(let group, _) = entries[index - row - 1] else { return }
            view.content = builder.content(member, row: row, labelWidth: TransferCardBuilder.labelWidth(group), item: torrent)
        }
    }

    private func applyEmphasis(_ emphasized: Bool) {
        for item in collectionView.visibleItems() {
            (item.view as? CardElementView)?.isEmphasized = emphasized
        }
    }

    private func ids(_ paths: Set<IndexPath>) -> [String] {
        var seen = Set<String>()
        return paths.sorted().flatMap { entries.indices.contains($0.item) ? entries[$0.item].ids : [] }.filter { seen.insert($0).inserted }
    }

    // MARK: Episode groups

    /// A click on a group's button, or a double-click on its card; false when the element has no such action.
    private func toggleGroup(at path: IndexPath, isButton: Bool) -> Bool {
        guard entries.indices.contains(path.item), case .group(let group, _) = entries[path.item] else { return false }
        toggleGroup(group.key)
        return true
    }

    private func toggleGroup(_ key: String) {
        if let index = expanded.firstIndex(of: key) {
            // Hidden rows can't stay selected on their own.
            let selection = model.list.selection
            for case .group(let group, _) in entries where group.key == key && !group.ids.allSatisfy(selection.contains) {
                model.list.selection = selection.subtracting(group.ids)
            }
            expanded.remove(at: index)
        } else {
            expanded.append(key)
        }
        expanded = expanded.suffix(Self.maxSavedGroups)
        model.gui.defaults.set(expanded, forKey: GUIPreferenceKey.expandedEpisodeGroups.rawValue)
        regroup()
    }

    /// Forget the groups opened longest ago beyond this.
    private static let maxSavedGroups = 100

    /// Space opens or closes the selected groups.
    private func toggleSelectedGroups() -> Bool {
        let keys = collectionView.selectionIndexPaths.compactMap { path -> String? in
            guard entries.indices.contains(path.item), case .group(let group, _) = entries[path.item] else { return nil }
            return group.key
        }
        keys.forEach(toggleGroup)
        return !keys.isEmpty
    }

    // MARK: Selection

    private func applySelection(_ selection: Set<String>, scroll: Bool) {
        // Episodes selected elsewhere (the list view) are shown rather than selected out of sight.
        let hidden = list.partlySelectedCollapsedGroups(selection)
        if !hidden.isEmpty {
            expanded = Array((expanded + hidden.sorted()).suffix(Self.maxSavedGroups))
            list = makeEntries()
            isApplyingSelection = true
            layout.invalidateLayout()
            collectionView.reloadData()
            isApplyingSelection = false
        }
        let paths = Set(list.indexes(selecting: selection).map { IndexPath(item: $0, section: 0) })
        guard paths != collectionView.selectionIndexPaths else { return }
        isApplyingSelection = true
        collectionView.selectionIndexPaths = paths
        isApplyingSelection = false
        if scroll, let first = paths.min() {
            collectionView.scrollToItems(at: [first], scrollPosition: .nearestHorizontalEdge)
        }
    }

    private func selectionDidChange() {
        guard !isApplyingSelection else { return }
        let selection = list.ids(selectedAt: Set(collectionView.selectionIndexPaths.map(\.item)), previous: model.list.selection)
        if selection != model.list.selection { model.list.selection = selection }
        // A group's card and rows follow each other once the collection view is done with this change.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            applySelection(model.list.selection, scroll: false)
        }
    }

    /// Arrow keys. With Shift, the reached element joins the selection.
    private func move(_ direction: CardGrid.Direction, extends: Bool) {
        let selected = collectionView.selectionIndexPaths.map(\.item)
        // From the element reached last, else from the selection's edge; a group's rows don't count when its card is selected.
        let cards = selected.filter { index in
            guard case .episode(_, let row, _) = entries[index] else { return true }
            return !selected.contains(index - row - 1)
        }
        let isForward = direction == .right || direction == .down
        let start = moveIndex.flatMap { selected.contains($0) ? $0 : nil } ?? (isForward ? cards.max() : cards.min())
        guard let target = start.map({ layout.grid.index(direction, from: $0, entries: entries) }) ?? (entries.isEmpty ? nil : 0) else { return }
        moveIndex = target
        let ids = Set(entries[target].ids)
        model.list.selection = extends ? model.list.selection.union(ids) : ids
        applySelection(model.list.selection, scroll: false)
        collectionView.scrollToItems(at: [IndexPath(item: target, section: 0)], scrollPosition: .nearestHorizontalEdge)
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        selectionDidChange()
    }

    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) {
        selectionDidChange()
    }

    // MARK: Data source

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let isEpisode = entries.indices.contains(indexPath.item) && entries[indexPath.item].isEpisode
        let item = collectionView.makeItem(withIdentifier: isEpisode ? EpisodeRowItem.identifier : TransferCardItem.identifier, for: indexPath)
        configure(item, at: indexPath.item, builder: builder, emphasized: self.collectionView.isEmphasized)
        return item
    }

    // MARK: Layout

    private func makeGrid(columns: Int, cardWidth: CGFloat) -> CardGrid {
        let builder = builder
        let cards = entries.indices.filter { !entries[$0].isEpisode }
        let rows = heights.rowHeights(ids: cards.compactMap { entries[$0].cardID }, columns: columns, cardWidth: cardWidth) {
            layoutInput(at: cards[$0], builder: builder)
        }
        let metrics = TransferCardMetrics.self
        return CardGrid(entries: entries, columns: columns, cardWidth: cardWidth, rowHeights: rows, metrics: CardGrid.Metrics(
            spacing: metrics.spacing, stackInset: metrics.stackInset, trayInset: metrics.trayInset, episodeHeight: metrics.episodeHeight
        ))
    }

    // MARK: Menu and keys

    private func menu(for paths: Set<IndexPath>) -> NSMenu? {
        let targets = ids(paths).compactMap { itemByID[$0] }
        guard !targets.isEmpty else { return nil }
        let menu = TransferContextMenu(selection: TorrentSelection(model: model, items: targets)).makeMenu()
        let groups = paths.compactMap { path -> (key: String, isExpanded: Bool)? in
            guard case .group(let group, let isExpanded) = entries[path.item] else { return nil }
            return (group.key, isExpanded)
        }
        if groups.count == 1, let group = groups.first {
            let title = TransferCardView.disclosureTitle(isExpanded: group.isExpanded)
            let toggle = NSMenuItem(title: title, action: #selector(ClosureMenuTarget.invoke), keyEquivalent: "")
            let target = ClosureMenuTarget { [weak self] in self?.toggleGroup(group.key) }
            toggle.target = target
            toggle.representedObject = target
            menu.insertItem(toggle, at: 0)
            menu.insertItem(.separator(), at: 1)
        }
        return menu
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        if event.charactersIgnoringModifiers == " ", event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) {
            return toggleSelectedGroups()
        }
        guard event.specialKey == .f2, model.list.selection.count == 1, let id = model.list.selection.first else { return false }
        model.requestRename(id)
        return true
    }

    // MARK: Drag and drop

    func collectionView(_ collectionView: NSCollectionView, canDragItemsAt indexPaths: Set<IndexPath>, with event: NSEvent) -> Bool {
        true
    }

    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> (any NSPasteboardWriting)? {
        guard entries.indices.contains(indexPath.item) else { return nil }
        // One item per dragged card; the sidebar decodes and merges them.
        let item = NSPasteboardItem()
        item.setString(TorrentDragPayload.encode(entries[indexPath.item].ids), forType: .string)
        return item
    }

    func collectionView(
        _ collectionView: NSCollectionView, validateDrop draggingInfo: any NSDraggingInfo,
        proposedIndexPath proposedDropIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
        dropOperation proposedDropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        guard draggingInfo.draggingSource as? NSCollectionView !== collectionView,
              !TransferTableController.droppedItems(draggingInfo).isEmpty else { return [] }
        return .copy
    }

    func collectionView(
        _ collectionView: NSCollectionView, acceptDrop draggingInfo: any NSDraggingInfo, indexPath: IndexPath,
        dropOperation: NSCollectionView.DropOperation
    ) -> Bool {
        model.handleDrop(TransferTableController.droppedItems(draggingInfo))
    }
}
