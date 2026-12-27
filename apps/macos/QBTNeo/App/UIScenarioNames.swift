#if DEBUG
import AppKit

/// Scenarios "sorting" (Sort By in the View menu and the Command Palette, for
/// the list and the cards) and "name-rules" (the settings and the rules
/// editor's model against the cards). Demo data on a scratch `--profile`.
extension UIScenarios {
    static func sorting(_ d: UIDriver) async throws {
        try await waitRunning(d)
        let (window, hosted) = try await presentedMainWindow(d)
        defer { hosted?.close() }
        window.setContentSize(NSSize(width: 1_280, height: 780))
        let list = d.model.list
        d.model.gui.groupEpisodes = false
        d.model.gui.transferViewMode = .cards
        await d.pause(1.5)

        /// Sort By as opening the menu bar shows it.
        func sortMenu() -> NSMenu? {
            for item in NSApp.mainMenu?.items ?? [] {
                guard let menu = item.submenu else { continue }
                menu.delegate?.menuNeedsUpdate?(menu)
                menu.update()
                if let sort = menu.items.first(where: { $0.title == TransferSortMenu.title })?.submenu {
                    sort.delegate?.menuNeedsUpdate?(sort)
                    sort.update()
                    return sort
                }
            }
            return nil
        }
        func choose(_ title: String) async -> Bool {
            guard let menu = sortMenu(), let index = menu.items.firstIndex(where: { $0.title == title }) else { return false }
            menu.performActionForItem(at: index)
            await d.pause(0.8)
            return true
        }
        func cardNames() -> [String] {
            guard let collection = d.views(in: window, classNameContains: "TransferCardsCollectionView").first as? NSCollectionView else { return [] }
            return (0..<min(4, collection.numberOfItems(inSection: 0))).compactMap {
                (collection.item(at: IndexPath(item: $0, section: 0)) as? TransferCardItem)?.card.content.name
            }
        }

        d.log("View › Sort By: \(sortMenu().map(UIDriver.menuSummary) ?? "missing")")
        var chosen = await choose(TransferColumn.size.sortTitle)
        chosen = await choose(TransferSortMenu.descendingTitle) && chosen
        d.check(chosen && list.sortColumn == .size && !list.sortAscending, "the menu sorts by size, descending")
        let sizes = list.visibleItems.map(\.size)
        d.check(sizes == sizes.sorted(by: >) && Set(sizes).count > 1, "torrents are in that order")
        d.check(!cardNames().isEmpty && cardNames() == Array(list.visibleItems.prefix(4).map(\.name)), "so are the cards")
        d.check(sortMenu()?.items.first { $0.title == TransferColumn.size.sortTitle }?.state == .on, "the menu checks the field")
        d.check(sortMenu()?.items.contains { $0.title == TransferSortMenu.titleTitle } == false, "no name options while sorting by size")
        await d.shot("sorted-cards")

        CommandRegistry[.sortNamesByTitle].perform(CommandContext(selectionOf: d.model))
        CommandRegistry[.sortAscending].perform(CommandContext(selectionOf: d.model))
        await d.pause(0.8)
        d.check(list.sortColumn == .name && list.sortsNamesByTitle && list.sortAscending, "the palette sorts by title")
        d.check(sortMenu()?.items.first { $0.title == TransferSortMenu.titleTitle }?.state == .on, "the menu shows the name options")
        d.check(cardNames() == Array(list.visibleItems.prefix(4).map(\.name)), "the cards follow")

        // A column that is no field of the menu, as a header click sets it.
        list.sortOrder = [TransferSort(.popularity)]
        await d.pause(0.5)
        d.check(sortMenu()?.items.first { $0.title == TransferColumn.popularity.sortTitle }?.state == .on, "a header's own column is in the menu")
        d.model.gui.transferViewMode = .list
        await d.pause(1)
        await d.shot("sorted-list")
    }

    static func nameRules(_ d: UIDriver) async throws {
        try await waitRunning(d)
        let names = d.model.names
        let sample = "Harbor.Lights.S01E01.1080p.WEB-DL.ZORB.H.264-GROUP"
        func chips() -> [String] { names.parsed(sample)?.chips.map(\.text) ?? [] }
        let before = chips()
        d.check(before.contains("1080p") && !before.contains("Zorb!"), "built-in rules: \(before)")

        let editor = NameRulesEditorModel(names: names)
        editor.previewText = sample
        editor.selection = editor.rules.first?.id
        editor.add()
        guard var rule = editor.selectedRule else { throw UIDriver.Failure(description: "no new rule") }
        rule.name = "Zorb"
        rule.pattern = "ZORB("
        rule.template = "Zorb!"
        editor.update(rule)
        d.check(editor.issues[rule.id] != nil, "a broken pattern is reported while typing")
        d.check(!editor.save() && !names.isCustomized, "and cannot be saved")
        rule.pattern = "(a+)+b"
        editor.update(rule)
        d.log("nested quantifiers: \(editor.issues[rule.id]?.message ?? "no quick issue"), saved \(editor.validateForSaving())")
        rule.pattern = "ZORB"
        editor.update(rule)
        d.check(editor.preview.chips.contains { $0.text == "Zorb!" }, "the preview uses the draft")
        d.check(!chips().contains("Zorb!"), "the cards don't until it is saved")
        d.check(editor.save() && chips().contains("Zorb!"), "saving applies the rule")

        // Export, then import into a fresh editor.
        let file = FileManager.default.temporaryDirectory.appending(path: "name-rules-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try editor.exportData().write(to: file)
        names.resetToDefaults()
        d.check(!names.isCustomized && chips() == before, "reset brings the built-in rules back")
        let second = NameRulesEditorModel(names: names)
        second.importRules(from: file)
        d.check(second.rules.contains { $0.pattern == "ZORB" } && second.save() && chips().contains("Zorb!"), "imported rules work")
        try Data("not rules".utf8).write(to: file)
        let kept = second.rules
        second.importRules(from: file)
        d.check(second.rules == kept && second.notice != nil, "another file is refused: \(second.notice ?? "")")

        // The switches.
        d.model.gui.parseTorrentNames = false
        await d.pause(0.5)
        d.check(names.parsed(sample) == nil && !names.showsCardTags, "parsing off")
        d.model.gui.parseTorrentNames = true
        names.resetToDefaults()
        d.check(SettingsCatalogCheck.problems().isEmpty, "settings catalog: \(SettingsCatalogCheck.problems())")
        let found = SettingsSearch.search("regex").first.map { "\($0)" } ?? "nothing"
        d.check(found.contains("GUI/TorrentNames"), "settings search finds the rules")
    }
}
#endif
