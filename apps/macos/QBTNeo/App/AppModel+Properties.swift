import AppKit

/// Actions of the properties tabs (trackers, peers, HTTP sources, content).
extension AppModel {
    func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: Trackers

    /// Real tracker URLs among table row IDs (sticky and endpoint rows excluded).
    func trackerURLs(rowIDs: Set<String>) -> [String] {
        properties.trackerRows.filter { rowIDs.contains($0.id) && $0.isRealTracker }.map(\.url)
    }

    func selectedTrackerURLs() -> [String] { trackerURLs(rowIDs: properties.trackerSelection) }

    /// Tracker messages of the selected rows, each once, for "Copy Error Message".
    func trackerMessages(rowIDs: Set<String>) -> [String] {
        var seen = Set<String>()
        return properties.trackerRows
            .filter { rowIDs.contains($0.id) && !$0.message.isEmpty }
            .map(\.message)
            .filter { seen.insert($0).inserted }
    }

    func requestEditTracker(hash: String, rowIDs: Set<String>) {
        guard let url = trackerURLs(rowIDs: rowIDs).last else { return }
        sheet = .textPrompt(TextPromptRequest(
            title: String(localized: "Tracker editing"), label: String(localized: "Tracker URL:"), text: url,
            purpose: .editTracker(id: hash, url: url)
        ))
    }

    func removeSelectedTrackers(hash: String) {
        let urls = selectedTrackerURLs()
        guard !urls.isEmpty else { return }
        perform { try $0.removeTrackers(hash: hash, urls: urls) }
    }

    func trackerURLProviders() -> [NSItemProvider] {
        let urls = selectedTrackerURLs()
        return urls.isEmpty ? [] : [NSItemProvider(object: urls.joined(separator: "\n") as NSString)]
    }

    /// Tier − 1 (floor 0) or + 1 for the selected trackers; rewrites the list.
    func shiftTrackerTiers(hash: String, by delta: Int64) {
        let selected = Set(selectedTrackerURLs())
        guard !selected.isEmpty else { return }
        let entries = properties.trackerEntries.filter { $0.tier >= 0 }.map { entry in
            TrackerTierEntry(url: entry.url, tier: selected.contains(entry.url) ? max(entry.tier + delta, 0) : entry.tier)
        }
        perform { try $0.replaceTrackers(hash: hash, trackers: entries) }
    }

    // MARK: Peers

    func requestAddPeers(_ item: TorrentItem) {
        sheet = .addPeers(ids: [item.id])
    }

    /// Why "Add peers…" is disabled for this torrent, if it is.
    func addPeersDisabledReason(_ item: TorrentItem) -> String? {
        if item.isPrivate == true { return String(localized: "Cannot add peers to a private torrent") }
        if item.state.isChecking { return String(localized: "Cannot add peers when the torrent is checking") }
        if item.state.isQueued { return String(localized: "Cannot add peers when the torrent is queued") }
        return nil
    }

    func selectedPeers(_ ids: Set<String>) -> [PeerRow] {
        properties.peers.filter { ids.contains($0.id) }
    }

    func copyPeers(_ ids: Set<String>) {
        copyToPasteboard(selectedPeers(ids).map(\.endpoint).joined(separator: "\n"))
    }

    func requestBanPeers(_ ids: Set<String>) {
        let peers = selectedPeers(ids).map(\.info.ip)
        guard !peers.isEmpty else { return }
        confirmation = .banPeers(peers: peers)
    }

    // MARK: HTTP sources

    func requestAddWebSeed(_ hash: String) {
        sheet = .textPrompt(TextPromptRequest(
            title: String(localized: "Add web seed"), label: String(localized: "Add web seed:"), text: "http://www.",
            purpose: .addWebSeed(id: hash)
        ))
    }

    func requestEditWebSeed(_ hash: String, url: String) {
        sheet = .textPrompt(TextPromptRequest(
            title: String(localized: "Web seed editing"), label: String(localized: "Web seed URL:"), text: url,
            purpose: .editWebSeed(id: hash, url: url)
        ))
    }

    func removeWebSeeds(_ hash: String, urls: [String]) {
        guard !urls.isEmpty else { return }
        perform { try $0.removeWebSeeds(hash: hash, urls: urls) }
    }

    // MARK: Content

    /// Sends priority changes produced by the file tree to the core.
    func applyFilePriorities(_ hash: String, _ changes: [FilePriority: [Int64]]) {
        guard !changes.isEmpty else { return }
        perform { client in
            for (priority, indexes) in changes {
                try client.setFilePriority(hash: hash, indexes: indexes, priority: priority)
            }
        }
    }

    /// On-disk URL of a content node.
    func contentURL(_ item: TorrentItem, _ node: FileNode) -> URL {
        URL(filePath: item.savePath).appending(path: node.path)
    }

    func openContent(_ item: TorrentItem, _ node: FileNode) {
        let url = contentURL(item, node)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            alert = AppAlert(title: String(localized: "Open failed"),
                             message: String(localized: "The file \"\(url.path(percentEncoded: false))\" does not exist yet."))
            return
        }
        NSWorkspace.shared.open(url)
    }

    func revealContent(_ item: TorrentItem, _ nodes: [FileNode]) {
        let urls = nodes.map { contentURL(item, $0) }
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
        // Nothing on disk yet: show the save folder, like a single missing file does.
        NSWorkspace.shared.activateFileViewerSelecting(existing.isEmpty ? Array(urls.prefix(1)) : existing)
    }

    /// "Do not download and delete files" for the selected content, after a confirmation.
    func requestDeleteContent(_ item: TorrentItem, _ nodes: [FileNode]) {
        let tree = properties.files
        let indexes = nodes.flatMap { tree.files(under: $0) }.map { Int64($0.fileIndex) }
        guard !indexes.isEmpty else { return }
        let toTrash = corePreferences.advanced.torrentContentRemoveOption == .moveToTrash
        confirmation = .deleteContent(hash: item.id, indexes: Array(Set(indexes)).sorted(), toTrash: toTrash)
    }

    func deleteContent(hash: String, indexes: [Int64]) {
        performAsync { client in
            let failed = try await client.deleteFiles(hash: hash, indexes: indexes)
            guard failed > 0 else { return }
            await MainActor.run {
                self.alert = AppAlert(title: String(localized: "Delete failed"),
                                      message: String(localized: "\(failed) file(s) could not be deleted. See the execution log for details."))
            }
        }
    }

    func requestRenameContent(_ item: TorrentItem, _ node: FileNode) {
        sheet = .textPrompt(TextPromptRequest(
            title: String(localized: "Renaming"), label: String(localized: "New name:"), text: node.name,
            selectsBaseName: !node.isFolder, purpose: .renameFile(id: item.id, path: node.path, isFolder: node.isFolder)
        ))
    }
}
