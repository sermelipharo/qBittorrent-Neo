#if DEBUG
import AppKit

/// The filters sidebar end to end: rows, selection both ways, collapsing, context menus and drops.
extension UIScenarios {
    static func sidebar(_ d: UIDriver) async throws {
        try await waitRunning(d)
        _ = await d.wait(timeout: 20) { !d.model.list.visibleItems.isEmpty && !d.model.trackers.sortedHosts.isEmpty }
        guard let window = d.model.mainWindow,
              let outline = d.views(in: window, classNameContains: "SidebarOutlineView").first as? SidebarOutlineView,
              let controller = outline.delegate as? SidebarController else {
            throw UIDriver.Failure(description: "no sidebar")
        }
        await d.ensureKey(window)
        let list = d.model.list
        let gui = d.model.gui
        func row(_ item: SidebarItem) -> Int {
            (0 ..< outline.numberOfRows).first { (outline.item(atRow: $0) as? SidebarEntry)?.item == item } ?? -1
        }
        func select(_ item: SidebarItem) async {
            outline.selectRowIndexes([row(item)], byExtendingSelection: false)
            await d.pause(0.4)
        }

        d.log("rows: " + (0 ..< outline.numberOfRows).compactMap { (outline.item(atRow: $0) as? SidebarEntry)?.title }.joined(separator: " | "))
        d.check(outline.numberOfRows > 20, "the sidebar lists its filters (\(outline.numberOfRows))")
        d.check(outline.selectedRowIndexes == [row(.status(.all))], "All is selected at launch")

        // Selection both ways, one row per section.
        await select(.status(.seeding))
        d.check(list.statusFilter == .seeding, "a status row filters the list")
        guard let category = d.model.categories.tree.first?.id, let tag = d.model.tags.sortedTags.first else {
            throw UIDriver.Failure(description: "the demo has no categories or tags")
        }
        await select(.category(.category(category)))
        d.check(list.statusFilter == .seeding && list.categoryFilter == .category(category), "a category combines with the status")
        d.check(outline.selectedRowIndexes == [row(.status(.seeding)), row(.category(.category(category)))], "both rows stay selected")
        list.resetSidebarFilters()
        await d.pause(0.4)
        d.check(outline.selectedRowIndexes == [row(.status(.seeding))], "a reset in the model reaches the sidebar (it keeps the status)")
        await select(.status(.all))

        // Collapsing a section resets its filter and is remembered.
        await select(.tag(.tag(tag)))
        let rows = outline.numberOfRows
        if let section = (0 ..< rows).compactMap({ outline.item(atRow: $0) as? SidebarEntry }).first(where: { $0.section == .tag }) {
            outline.collapseItem(section)
            await d.pause(0.4)
            d.check(!gui.tagSectionExpanded && list.tagFilter == .all && outline.numberOfRows < rows, "collapsing Tags resets its filter")
            gui.tagSectionExpanded = true
            await d.pause(0.4)
            d.check(outline.isItemExpanded(section) && outline.numberOfRows == rows, "Tags expands again from the setting")
        }

        // Rows come and go with the settings.
        gui.separateTrackerStatusFilter.toggle()
        await d.pause(0.5)
        d.check(row(.trackerStatus(.all)) >= 0 && row(.tracker(.warning)) < 0, "Tracker Status becomes a section of its own")
        gui.separateTrackerStatusFilter.toggle()
        await d.pause(0.5)

        // Drops of torrents.
        let id = list.visibleItems[0].id
        for (item, name) in [(SidebarItem.tag(.tag(tag)), "tag"), (.category(.category(category)), "category")] {
            let drag = SidebarTestDrag(text: TorrentDragPayload.encode([id]))
            let entry = outline.item(atRow: row(item))
            let index = NSOutlineViewDropOnItemIndex
            d.check(controller.outlineView(outline, validateDrop: drag, proposedItem: entry, proposedChildIndex: index) == .copy
                        && controller.outlineView(outline, acceptDrop: drag, item: entry, childIndex: index), "a \(name) accepts a torrent")
        }
        await d.pause(1.5)
        let dropped = d.model.transfers.items.first { $0.id == id }
        d.check(dropped?.category == category && dropped?.tags.contains(tag) == true, "the dropped torrent gets the category and the tag")
        let plain = SidebarTestDrag(text: "just text")
        d.check(controller.outlineView(outline, validateDrop: plain, proposedItem: outline.item(atRow: row(.tag(.tag(tag)))),
                                       proposedChildIndex: NSOutlineViewDropOnItemIndex).isEmpty, "other text is refused")

        // Context menus.
        d.check(await d.contextMenuPerform(table: outline, row: row(.category(.category(category))), title: "Edit Category…"),
                "a category row has its menu")
        d.check(d.model.sheet != nil, "Edit Category… opens its sheet")
        d.model.sheet = nil
        await d.shot("sidebar")
    }
}

/// A drag session carrying `text`, for calling the drop methods directly.
@MainActor
private final class SidebarTestDrag: NSObject, @MainActor NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingDestinationWindow: NSWindow? = nil
    let draggingSourceOperationMask: NSDragOperation = .copy
    let draggingLocation = NSPoint.zero
    let draggedImageLocation = NSPoint.zero
    let draggedImage: NSImage? = nil
    let draggingSource: Any? = nil
    let draggingSequenceNumber = 1
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    let springLoadingHighlight = NSSpringLoadingHighlight.none

    init(text: String) {
        super.init()
        draggingPasteboard.clearContents()
        draggingPasteboard.setString(text, forType: .string)
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
                                searchOptions: [NSPasteboard.ReadingOptionKey: Any],
                                using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
#endif
