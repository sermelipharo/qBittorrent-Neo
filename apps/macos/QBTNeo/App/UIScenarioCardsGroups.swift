#if DEBUG
import AppKit

/// Scenario "cards-groups": a season's episodes as one card (demo data, scratch
/// `--profile`). Opening and closing by button, Space, double-click and
/// VoiceOver, selection of the card and its rows, arrow keys, the context
/// menu, dragging, the "Group Episodes" switch and an episode selected in the
/// list view.
extension UIScenarios {
    static func cardsGroups(_ d: UIDriver) async throws {
        try await waitRunning(d)
        let (window, hosted) = try await presentedMainWindow(d)
        defer { hosted?.close() }
        window.setContentSize(NSSize(width: 1_180, height: 780))
        let list = d.model.list
        d.model.gui.transferViewMode = .cards
        await d.pause(2)
        guard let collection = d.views(in: window, classNameContains: "TransferCardsCollectionView").first as? TransferCardsCollectionView else {
            throw UIDriver.Failure(description: "no cards view")
        }
        window.makeFirstResponder(collection)
        let episodes = list.visibleItems.filter { $0.name.hasPrefix("Harbor.Lights.") }.sorted { $0.name < $1.name }
        let all = Set(episodes.map(\.id))
        let total = list.visibleItems.count
        let count = { collection.numberOfItems(inSection: 0) }
        d.check(all.count == 6 && count() == total - 5, "six episodes share a card (\(count()) elements, \(total) torrents)")

        list.selection = all
        await d.pause(0.6)
        guard let group = collection.selectionIndexPaths.first, collection.selectionIndexPaths.count == 1 else {
            throw UIDriver.Failure(description: "selecting all episodes selects the card: \(collection.selectionIndexPaths)")
        }
        collection.scrollToItems(at: [group], scrollPosition: .centeredVertically)
        await d.pause(0.6)
        func card() -> TransferCardView? { (collection.item(at: group) as? TransferCardItem)?.card }
        func path(_ row: Int) -> IndexPath { IndexPath(item: group.item + 1 + row, section: 0) }
        func pressButton() {
            guard let card = card() else { return }
            let metrics = TransferCardMetrics.self
            let x = card.bounds.width - metrics.padding - metrics.stateSymbolBox - metrics.stateSymbolGap - metrics.disclosureSize.width / 2
            let point = card.convert(NSPoint(x: x, y: metrics.padding + metrics.titleLineHeight / 2), to: nil)
            if let event = d.mouse(.leftMouseDown, at: point, in: window) { collection.mouseDown(with: event) }
        }
        d.log("group label: \(card()?.accessibilityLabel() ?? "")")

        // Opening and closing.
        pressButton()
        await d.pause(0.6)
        d.check(count() == total + 1, "the button opens the list (\(count()))")
        d.check(card()?.content.isExpanded == true, "the button shows the open state")
        d.check(collection.selectionIndexPaths == Set([group] + (0..<6).map(path)), "the card's rows are selected with it")
        d.check((collection.item(at: path(4)) as? EpisodeRowItem)?.row.content.label == "E05", "rows are in episode order")
        d.log("row label: \((collection.item(at: path(4)) as? EpisodeRowItem)?.row.accessibilityLabel() ?? "")")
        d.keyNow(" ", code: 49, window: window)
        await d.pause(0.6)
        d.check(count() == total - 5, "Space closes the list")
        let button = (card()?.accessibilityChildren() as? [NSAccessibilityElement])?.last
        d.check(button?.accessibilityRole() == .button && button?.accessibilityPerformPress() == true, "VoiceOver has the button")
        await d.pause(0.6)
        d.check(count() == total + 1, "VoiceOver's press opens the list")

        // Selection, as the collection view reports clicks.
        func change(_ selected: Set<IndexPath>, removed: Bool = false) async {
            collection.selectionIndexPaths = selected
            if removed {
                collection.delegate?.collectionView?(collection, didDeselectItemsAt: selected)
            } else {
                collection.delegate?.collectionView?(collection, didSelectItemsAt: selected)
            }
            await d.pause(0.4)
        }
        await change([path(1)])
        d.check(list.selection == [episodes[1].id] && collection.selectionIndexPaths == [path(1)], "a row selects one episode")
        await change([group])
        d.check(list.selection == all && collection.selectionIndexPaths.count == 7, "the card selects all episodes")
        await change(Set([group] + [0, 1, 3, 4, 5].map(path)), removed: true)
        d.check(list.selection == all.subtracting([episodes[2].id]) && !collection.selectionIndexPaths.contains(group), "⌘-click takes one episode out")

        // Arrow keys.
        func arrow(_ key: Int, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) async {
            d.keyNow(UnicodeScalar(key).map { String(Character($0)) } ?? "", code: code, modifiers: modifiers, window: window)
            await d.pause(0.3)
        }
        list.selection = all
        await d.pause(0.4)
        await arrow(NSDownArrowFunctionKey, 125)
        d.check(list.selection == [episodes[0].id], "down goes from the card to its first episode")
        await arrow(NSDownArrowFunctionKey, 125, .shift)
        d.check(list.selection == [episodes[0].id, episodes[1].id], "Shift-down adds the next one")
        await arrow(NSLeftArrowFunctionKey, 123)
        d.check(list.selection == all, "left goes back to the card")

        // Context menu and dragging.
        list.selection = [episodes[0].id]
        await d.pause(0.4)
        // The point is taken last: the demo's live data can move the rows meanwhile.
        if let row = collection.item(at: path(3))?.view,
           let event = d.mouse(.rightMouseDown, at: row.convert(NSPoint(x: 200, y: 10), to: nil), in: window) {
            let menu = collection.menu(for: event)
            d.log("row menu: \(menu.map(UIDriver.menuSummary) ?? "none")")
            d.check(menu != nil && (collection.item(at: path(3)) as? EpisodeRowItem)?.row.isMenuTarget == true, "a row has the context menu")
            if let menu { collection.didCloseMenu(menu, with: nil) }
        }
        if let event = card().flatMap({ d.mouse(.rightMouseDown, at: $0.convert(NSPoint(x: 60, y: 60), to: nil), in: window) }) {
            let menu = collection.menu(for: event)
            d.check(menu?.items.first?.title == TransferCardView.disclosureTitle(isExpanded: true), "the card's menu can close the list")
            if let menu { collection.didCloseMenu(menu, with: nil) }
        }
        let dragged = collection.delegate?.collectionView?(collection, pasteboardWriterForItemAt: group) as? NSPasteboardItem
        d.check(dragged?.string(forType: .string) == TorrentDragPayload.encode(episodes.map(\.id)), "dragging the card drags every episode")

        // Closing with one episode selected, then selecting an episode in the list view.
        list.selection = [episodes[2].id]
        await d.pause(0.4)
        pressButton()
        await d.pause(0.6)
        d.check(count() == total - 5 && list.selection.isEmpty, "closing deselects a single hidden episode")
        d.model.gui.transferViewMode = .list
        await d.pause(1)
        list.selection = [episodes[2].id]
        d.model.gui.transferViewMode = .cards
        await d.pause(1.5)
        let rebuilt = d.views(in: window, classNameContains: "TransferCardsCollectionView").first as? NSCollectionView
        d.check(rebuilt?.numberOfItems(inSection: 0) == total + 1 && rebuilt?.selectionIndexPaths == [path(2)],
                "an episode selected in the list view opens its group")

        // The switch.
        d.model.gui.groupEpisodes = false
        await d.pause(0.8)
        d.check(rebuilt?.numberOfItems(inSection: 0) == total && list.selection == [episodes[2].id], "without grouping every torrent has a card")
        d.model.gui.groupEpisodes = true
        await d.pause(0.8)
        d.check(rebuilt?.numberOfItems(inSection: 0) == total + 1, "grouping again")

        // Two episodes look like two cards, not three.
        list.selection = []
        d.model.gui.useRegexFilter = true
        list.searchText = "Harbor.*E0[12]"
        let filtered = await d.wait(timeout: 5) { list.visibleItems.count == 2 }
        await d.pause(0.6)
        if let rebuilt, let open = (rebuilt.item(at: IndexPath(item: 0, section: 0)) as? TransferCardItem)?.card, open.content.isExpanded == true,
           let button = (open.accessibilityChildren() as? [NSAccessibilityElement])?.last {
            _ = button.accessibilityPerformPress()
            await d.pause(0.6)
        }
        let pair = (rebuilt?.item(at: IndexPath(item: 0, section: 0)) as? TransferCardItem)?.card.content
        d.check(filtered && pair?.isExpanded == false && pair?.cardsBehind == 1, "one card behind a group of two (\(pair?.cardsBehind ?? -1))")
        await d.shot("group-of-two")
        list.searchText = ""
        d.model.gui.useRegexFilter = false
        _ = await d.wait(timeout: 5) { list.visibleItems.count == total }
    }
}
#endif
