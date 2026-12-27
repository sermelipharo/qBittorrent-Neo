import CoreGraphics
import Foundation
import Testing

@Suite("Episode grouping")
struct EpisodeGroupingTests {
    private let parser = NameParser(rules: NameRuleDefaults.rules)

    private func tag(_ name: String) -> EpisodeTag? { EpisodeTag(parser.parse(name)) }

    private func entries(_ names: [String], expanded: Bool = false) -> CardEntries {
        let tags = Dictionary(uniqueKeysWithValues: names.compactMap { name in tag(name).map { (name, $0) } })
        return CardEntries(ids: names, tags: tags, expanded: expanded ? Set(tags.values.map(\.key)) : [])
    }

    private func show(_ episode: String, _ rest: String = "1080p.WEB-DL.H.264-KITE") -> String { "Harbor.Lights.\(episode).\(rest)" }

    @Test("Reads the season and episode")
    func readsTag() throws {
        let single = try #require(tag(show("S01E05")))
        #expect(single.season == 1)
        #expect(single.episodes == 5...5)
        #expect(single.label == "E05")
        #expect(tag(show("S01E05E06"))?.label == "E05–E06")
        let fansub = try #require(tag("[KITE] Harbor Lights - 07 (1080p)"))
        #expect(fansub.season == nil)
        #expect(fansub.episodes == 7...7)
    }

    @Test("Packs and other names have no episode", arguments: [
        "Harbor.Lights.S01.1080p.WEB-DL.H.264-KITE", "Harbor.Lights.S01-S03.1080p.WEB-DL.H.264-KITE",
        "Harbor.Lights.S01E01-E12.1080p.WEB-DL.H.264-KITE", "Quiet Orbit (2024) [2160p]", "example-linux-1.2.iso",
    ])
    func packs(name: String) {
        #expect(tag(name) == nil)
    }

    @Test("Only the same season with the same release properties belongs together")
    func keys() {
        let base = tag(show("S01E01"))?.key
        #expect(base != nil)
        #expect(tag(show("S01E02"))?.key == base)
        #expect(tag(show("S01E02", "REPACK.1080p.WEB-DL.H.264-KITE"))?.key == base)
        #expect(tag("harbor lights S01E03 1080p WEB-DL H.264-KITE")?.key == base)
        for other in [show("S02E02"), show("S01E02", "720p.WEB-DL.H.264-KITE"), show("S01E02", "1080p.BluRay.H.264-KITE"),
                      show("S01E02", "1080p.WEB-DL.H.265-KITE"), show("S01E02", "1080p.WEB-DL.H.264-HERON"),
                      "Harbor.Nights.S01E02.1080p.WEB-DL.H.264-KITE"] {
            #expect(tag(other)?.key != base, "\(other)")
        }
    }

    @Test("Summarizes episodes with gaps")
    func summary() {
        #expect(EpisodeGroup.summary([1...1, 2...2, 3...4, 7...7]) == "E01–E04, E07")
        #expect(EpisodeGroup.summary([2...2, 2...2, 9...9, 10...10]) == "E02, E09–E10")
    }

    @Test("A group stands at its first episode's place, episodes in order")
    func arranges() throws {
        let names = ["Quiet Orbit", show("S01E03"), "Paper Mountains", show("S01E01"), show("S02E01")]
        let list = entries(names)
        #expect(list.entries.count == 4)
        guard case .group(let group, false) = list.entries[1] else { Issue.record("no group"); return }
        #expect(group.members.map(\.label) == ["E01", "E03"])
        #expect(group.chips.prefix(2).map(\.text) == ["S01", "E01, E03"])
        #expect(list.entries[3] == .torrent(names[4]))
        #expect(list.index(of: names[1]) == 1)

        let open = entries(names, expanded: true)
        #expect(open.entries.map(\.isEpisode) == [false, false, true, true, false, false])
        #expect(open.indexes(showing: names[1]) == [3, 1])
        #expect(!open.hasSameShape(as: list))
    }

    @Test("Two copies of one episode stay apart")
    func copies() {
        #expect(entries([show("S01E03"), show("S01E03", "REPACK.1080p.WEB-DL.H.264-KITE")]).entries.allSatisfy { $0.ids.count == 1 })
    }

    @Test("Selecting an expanded group and its rows")
    func selection() {
        let names = ["Quiet Orbit", show("S01E01"), show("S01E02"), show("S01E03")]
        let all = Set(names[1...])
        let list = entries(names, expanded: true) // 0 card, 1 group, 2...4 rows
        #expect(list.ids(selectedAt: [1], previous: []) == all)
        #expect(list.indexes(selecting: all) == [1, 2, 3, 4])
        #expect(list.ids(selectedAt: [3], previous: all) == [names[2]])
        #expect(list.ids(selectedAt: [1, 2, 4], previous: all) == [names[1], names[3]])
        #expect(list.ids(selectedAt: [2, 3, 4], previous: all).isEmpty)
        #expect(list.ids(selectedAt: [2, 3, 4], previous: [names[1], names[2]]) == all)
        #expect(list.ids(selectedAt: [1], previous: all) == all)
        #expect(list.ids(selectedAt: [1, 2], previous: [names[1]]) == all)
        #expect(list.indexes(selecting: [names[1]]) == [2])

        let closed = entries(names)
        #expect(closed.ids(selectedAt: [0, 1], previous: []) == Set(names))
        #expect(closed.indexes(selecting: all) == [1])
        #expect(closed.indexes(selecting: [names[1]]).isEmpty)
        #expect(closed.partlySelectedCollapsedGroups([names[1]]).count == 1)
        #expect(closed.partlySelectedCollapsedGroups(all).isEmpty)
    }

    @Test("Places the list under the group's row; arrow keys follow the picture")
    func grid() {
        let names = ["Quiet Orbit", show("S01E01"), show("S01E02"), "Paper Mountains", "Example Manga"]
        let list = entries(names, expanded: true) // 0 | 1 group, 2-3 rows | 4 | 5
        let metrics = CardGrid.Metrics(spacing: 12, stackStep: 4, trayInset: 6, episodeHeight: 28)
        let grid = CardGrid(entries: list.entries, columns: 3, cardWidth: 100, rowHeights: [80, 90], metrics: metrics)
        #expect(grid.bands == [[0, 1, 4], [2], [3], [5]])
        #expect(grid.trays == [.init(groupIndex: 1, frame: CGRect(x: 12, y: 104, width: 324, height: 68), pointerX: 174)])
        #expect(grid.frames[2] == CGRect(x: 18, y: 110, width: 312, height: 28))
        #expect(grid.frames[5] == CGRect(x: 12, y: 184, width: 100, height: 90))
        #expect(grid.height == 286)
        #expect(grid.indexes(from: 0, to: 50) == [0, 1, 4])
        #expect(grid.indexes(from: 120, to: 150) == [2, 3])

        #expect(grid.index(.right, from: 1, entries: list.entries) == 4)
        #expect(grid.index(.left, from: 3, entries: list.entries) == 1)
        #expect(grid.index(.down, from: 1, entries: list.entries) == 2)
        #expect(grid.index(.up, from: 2, entries: list.entries) == 1)
        #expect(grid.index(.down, from: 3, entries: list.entries) == 5)
        #expect(grid.index(.down, from: 5, entries: list.entries) == nil)

        let closed = CardGrid(entries: entries(names).entries, columns: 3, cardWidth: 100, rowHeights: [80, 90], metrics: metrics)
        #expect(closed.trays.isEmpty)
        #expect(closed.frames[1].height == 84)
    }

    @Test("A collapsed group looks like as many cards as it has episodes, up to three", arguments: [(2, 84), (3, 88), (6, 88)])
    func stack(episodes: Int, height: CGFloat) {
        let names = (1...episodes).map { show("S01E0\($0)") }
        let metrics = CardGrid.Metrics(spacing: 12, stackStep: 4, trayInset: 6, episodeHeight: 28)
        let grid = CardGrid(entries: entries(names).entries, columns: 1, cardWidth: 100, rowHeights: [80], metrics: metrics)
        #expect(grid.frames.map(\.height) == [height])
    }
}
