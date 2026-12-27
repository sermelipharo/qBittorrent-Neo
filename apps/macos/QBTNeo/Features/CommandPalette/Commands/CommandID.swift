import Foundation

/// Stable command identifiers (also the keys of the palette's recent items).
enum CommandID: String, CaseIterable, Sendable {
    // File
    case viewAsList, viewAsCards
    case sortByQueue, sortByName, sortByStatus, sortByProgress, sortBySize, sortByDownSpeed, sortByUpSpeed, sortByETA
    case sortByRatio, sortBySeeds, sortByPeers, sortByCategory, sortByAddedOn, sortByCompletedOn, sortByLastActivity, sortNamesByFullName, sortNamesByTitle
    case sortAscending, sortDescending
    case addTorrentFile, addTorrentLink
    // Torrents
    case start, stop, forceStart, remove, forceRecheck, forceReannounce
    case setLocation, rename, manageContent, editTrackers, setCategory, editTags, torrentOptions
    case previewFile, openDestination, exportTorrent
    case queueTop, queueUp, queueDown, queueBottom
    case startAll, stopAll
    // View
    case toggleStatusBar, toggleFiltersSidebar, toggleSpeedInTitle, toggleDetails
    case detailsGeneral, detailsTrackers, detailsPeers, detailsHTTPSources, detailsContent, detailsSpeed
    case resetFilters
    case searchEngine, rssReader, executionLog, statistics
    case lock, setLockPassword
    case globalSpeedLimits, alternativeSpeedLimits
    // Tools and help
    case torrentCreator, manageCookies, options, about, documentation
}
