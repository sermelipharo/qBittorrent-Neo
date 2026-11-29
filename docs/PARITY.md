# Parity status

What the SwiftUI app can do through the in-process qBittorrent core. The
behaviour behind every call is qBittorrent 5.3.0's own code; the bridge
only converts data. "Verified" means exercised against a real session
(smoke tool `core/tools/smoke.c` and/or the app with a scratch profile).

## Core client calls (`CoreClient`)

| Area | Calls | Status |
|---|---|---|
| Lifecycle | start (profile dir, WebUI port override), shutdown, event listener, version, buildInfo | Done, verified |
| Transfer list | syncMainData (record diffs: torrents, categories, tags, trackers, server state), resetMainData | Done, verified |
| Properties | properties, trackers (+ DHT/PeX/LSD rows, endpoints), webSeeds, files (+ availability), pieceStates, pieceAvailability, peers (+ host names, countries), exportTorrent | Done, verified (General, Trackers, Peers, HTTP Sources, Content, Speed tabs) |
| Adding | addTorrent (magnet / hash / http(s) URL / file / bytes, all options, extra trackers and web seeds, cookie), fetchMetadata (+ cancel), saveFetchedMetadata, duplicate handling (merge trackers) | Done, verified (Sintel magnet through the add dialog) |
| Torrent actions | start, stop, force start, remove (+ content: delete or trash per setting), recheck, reannounce, set location / save path / download path, rename torrent / file / folder, batch file rename (renameFiles, Manage Torrent Content), file priority, delete files (deleteFiles: Do Not Download and Delete Files, an app addition), auto TMM, per-torrent limits, share limits (with the 5.3 match any / all mode), super seeding, sequential, first/last piece, DHT/PeX/LSD per torrent, queue up/down/top/bottom | Done (stop / remove-with-files verified) |
| Trackers, peers, web seeds | add / edit / remove / replace trackers, add peers, ban peers, add / edit / remove web seeds | Done |
| Categories, tags | list, create, edit (save/download paths, share limits and mode), remove, set; tags list/create/delete/add/remove | Done |
| Global transfer | server state, alternative limits, global limits, speed history | Done, verified |
| Log | main log (level filter), peer log, clear | Done, verified |
| Preferences | all 233 fields of the app's `Preferences` record, read and write (only changed fields are written), including the 5.3 .torrent backups and stored search jobs | Done, verified (read all pages, write speed/BitTorrent/RSS, backup and search job fields) |

## Feature clients

| Client | Calls | Status |
|---|---|---|
| `AppInfoClient` | network interfaces / addresses, cookies get/set, test e-mail, WebUI password/username (`setPreferencesJson`), WebUI status, UI-lock PBKDF2 hash/verify, tracker favicons | Done |
| `RSSClient` | tree (with/without articles), articles, add folder/feed, set URL, per-feed refresh interval, remove, move, mark read, refresh, rules CRUD/rename, matching articles, preview of unsaved rule, clear episode history, import (JSON or legacy) / export (JSON, legacy), expression and episode-filter validation | Done, verified (feed, rule, validation) |
| `SearchClient` | Python status, plugins list, install (URL/path), uninstall, enable, update all, start (all / enabled / named plugins, max 5 concurrent), stop, status, paged results, delete, download through the plugin (nova2dl) then add; a job that finished normally carries the engines' stderr as `warning` (recovered from SearchHandler's "Error occurred in search engine" log line, see `api_search.cpp`) | Done, verified (plugin install, search run, engine warning via qbtneo-smoke) |
| `PluginsClient` | Lua plugins (qBittorrent 5.3's `PluginsEngine`): status, install from a local file, uninstall, enable/disable, invoke; engine started/stopped by `AdvancedPrefs.pluginsEnabled` | Done, verified (smoke: install Invocable/RunExternalProgram, update, same/older version refused, enable, invoke, uninstall, switch on/off at run time, refusal while off and with group/world-writable files) |
| `CreatorClient` | add task (v1/v2/hybrid, piece size, private, trackers, web seeds, comment, source, start seeding), list, task, .torrent bytes, delete, automatic piece size, piece count | Done, verified |

## Events (`CoreEvent`)

Emitted: torrentAdded, torrentFinished, torrentMetadataReceived,
torrentRemoved, fullDiskError, addTorrentFailed, duplicateTorrent,
allTorrentsFinished, rssUpdated (coalesced), searchUpdated,
searchPluginsUpdated, creatorTaskUpdated (polled 1 s while tasks run), log,
preferencesChanged, pluginsChanged.

Not emitted (no qBittorrent signal): torrentError (I/O errors arrive as
fullDiskError, as in qBittorrent's GUI), rssTorrentDownloaded,
externalAddressChanged, shutdownRequested.

## Application-level behaviour (from qBittorrent's application layer)

Ported into `NeoApplication`: profile and settings migration (`upgrade.cpp`),
first-run defaults, translation of core messages (`:/lang`), file logger,
"Run external program" on added/finished torrents (same argument splitting
and placeholders, no shell), e-mail notification on completion, WebUI
(GUI-mode semantics: no temporary password; refuses logins until a password
is set), RSS session and auto-downloader, watched folders, GeoIP, reverse
DNS, AddTorrentManager (download of .torrent URLs, auto-deletion of added
.torrent files), the Lua plugins engine (`PluginsEngine::initInstance` /
`freeInstance` at upstream's points, only while plugins are turned on).

Handled by the SwiftUI app instead (as in the sibling project): notifications,
Dock badge/menu, menu bar extra, "On downloads done" actions with
confirmation, UI lock, GUI-only preferences (UserDefaults).

## Differences and gaps

* `TorrentCreatorParams.ignoreShareLimits` is ignored (qBittorrent's
  creation manager has no such option); `optimizeAlignment` and
  `paddingFileLimit` only exist for libtorrent 1.2 and are ignored.
* `diskIoType`: qBittorrent's "Default" has no case in the app and is shown
  as memory-mapped (unchanged unless the user picks another value).
* `useSubcategories` is always true (qBittorrent 5.2 removed the option).
* `deleteFiles` (Do Not Download and Delete Files, not in qBittorrent) deletes
  the files (Trash or permanent per the content removal setting), sets them
  to Do not download and force-rechecks the torrent so it forgets their
  pieces; libtorrent has no call to drop single pieces.
* `webuiStatus().temporaryPassword` is always empty (GUI-mode WebUI).
* `clearLog` hides earlier messages (qBittorrent's logger has no clear).
* Duplicate torrents added from an http(s) URL report a `Conflict` error
  without the existing torrent's hash (the URL is downloaded first).
* Speed history: one sample per session statistics update (refresh
  interval) for 30 minutes, 30 s averages beyond.
* The IP geolocation database is loaded when a peer list is first shown
  (or at start-up when the WebUI is enabled), not at start-up as in
  qBittorrent; peer countries of the very first list may be missing while
  a fresh database downloads.
* WebUI enabled defaults to off (qBittorrent's GUI default; the core is
  built without GUI, where it defaults to on).
* With `--profile` the GUI settings are kept in the profile
  (`qBittorrent/config/gui-preferences.plist`) instead of the app's
  `UserDefaults`.
* `TrackerEntry.status` reports `updating` for trackers being announced
  (qBittorrent's GUI shows "Updating..." for the same flag).
* Single-instance handling and command-line torrent arguments of
  qBittorrent (ApplicationInstanceManager) are not used; macOS delivers
  files and magnet links to the running app.
* Manage Torrent Content (5.3, #24266): new paths with a `.` or `..`
  component are refused ("The new path is invalid: '%1'."); upstream
  accepts `../x` and moves the file out of the save path. Otherwise
  `renameFiles` does what upstream's
  `TorrentContentLayoutModel::applyChangedFilePaths` does on Apply:
  `TorrentContentHandler::renameFile(current path, new path)` for each
  changed file, one at a time, returning every thrown message (the dialog
  shows the first and "There are %n more renaming error(s)."). Each rename
  is checked against the paths before the batch (they change when
  libtorrent reports them), so a swap (`a` ↔ `b`) or a chain (`a → b`,
  `b → c`) fails with "The file already exists", as in qBittorrent. The
  sibling's batch planner (validation against the final layout, collision-
  free ordering through temporary names) is a qBit NeoRS improvement and
  is not ported. Differences: renames run in request order (file index
  order) where upstream iterates a `QHash` (unspecified order); the reply
  waits up to 5 s for libtorrent's rename reports so the refreshed list
  shows the new paths; an unknown file index reports "No such file" with
  index -1. Like upstream, paths with `..` components are accepted
  (`Path::isValid` skips `.`/`..`), so a file can be moved outside the
  save path (e.g. `../x`); qBit NeoRS refuses them.
* Manage Torrent Content UI: the Path column is a SwiftUI `Table` with a
  text field per row (click a path to edit; Escape reverts the edit);
  column layout in scene storage like the other tables. The sibling's
  AppKit table (double-click / Return to edit) and its
  `GUI/TorrentContentLayoutDialog/Columns` key are not ported; the
  `ContentLayoutEdits` unit tests are not ported (no unit-test target).
* Lua plugins: the engine is upstream's, so `PluginInfo` has only what it
  provides (ID, name, version, invocable, enabled) plus the file path, size
  and SHA-256 read by the bridge; `author`, `description`, `handlers`, the
  activity counters and `lastError` stay empty (the Plugins window hides
  those rows). Failures of `invoke` and of event handlers are only in the
  execution log, as in qBittorrent. Upstream has no enable switch (the
  engine is a build option that always runs); qBittorrent Neo adds the
  off-by-default switch, refuses to start the engine when the plugins
  folder or a plugin file is owned by someone else or group/world-writable,
  makes installed files 0600, refuses `.lua`-less names and files inside
  the plugins folder, and creates the folder 0700. Upstream's engine has no
  memory or enforceable time budget and runs plugins on the core thread
  (docs/SECURITY.md); the sibling's sandbox limits, plugins thread and
  logging of each program/e-mail are not available. The Plugins menu is a
  SwiftUI `CommandMenu` (the sibling builds an `NSMenu` with a delegate).
* App changes vs. the sibling project: `QtCoreClient` replaces the UniFFI
  `App`; About texts; speed graph buckets by timestamp; three table cells
  take their state as parameters instead of `@Environment` (accessibility
  hit-tests could build them outside the window environment); debug
  verification hooks.

## End-to-end UI scenarios (Debug, `scripts/ui-scenario.sh`)

The sibling project's in-process UI driver runs against the C++ core
(scratch profiles, windows hidden, app never activated); last run
2026-10-16:

| Scenario | What it drives | Result |
|---|---|---|
| `options-set`, `options-verify` | Add two .torrent files through the Add dialog; Torrent Options DHT/PeX/LSD switches on a public torrent (OK, reopen), Trackers tab rows "Disabled", private torrent switches checked and disabled; relaunch keeps them | 16/16, 8/8 |
| `lock-quit` | Lock password sheet (⌘L), lock screen, ⌘H, quit with a wrong password (error, stays locked), quit with the right one | 10/10, quits |
| `search-live`, `search-restore` | Search window with an installed (offline test) plug-in, two searches, stored tabs and results restored after relaunch | 3/3, 5/5 |
| `bunny` | Big Buck Bunny magnet typed into Add Links, metadata, Add, download limit in Torrent Options, Peers/Trackers/HTTP Sources/Content tabs, file priority, Stop/Start, Force Recheck, completion and seeding | 34/34 (276 MB; data deleted afterwards) |

## Measurements (Release, empty profile, `scripts/measure-idle.sh`)

Footprint after 25 s with the main window open, CPU and interrupt wake-ups
over the next 30 s; mean of 3 runs (Apple M-series, macOS 27).

| Build | Footprint | CPU | Wake-ups |
|---|---|---|---|
| Before (fresh profile: GeoIP downloaded and loaded) | 96.7 MB | 1.6 ms/s | 7.5/s |
| Before (GeoIP database on disk) | 73.6 MB | 2.1 ms/s | 6.5/s |
| After (fresh profile or database on disk) | 65.9 MB | 1.7 ms/s | 6.0/s |
| Before, Speed tab shown (`--assume-visible`, fresh profile) | 114.0 MB | 13.2 ms/s | 10.0/s |
| After, Speed tab shown | 84.4 MB | 9.7 ms/s | 9.1/s |
| qBit NeoRS Release (reference) | 80.1 MB | 0.8 ms/s | 5.3/s |

## Not done yet

* Automated unit tests of the bridge (beyond the smoke tool and the UI
  scenarios below).
* Notarization itself (needs a Developer ID certificate and the owner's
  Apple ID; `scripts/notarize.sh` is ready), Sparkle-style updates,
  universal (x86_64) build. Release builds still carry
  `disable-library-validation` (needed for ad-hoc signed builds).
* Localization of new About strings; translation of core messages follows
  the `locale` preference (qBittorrent's `.qm` files are embedded).
* Performance tuning for very large sessions (the transfer-list diff
  serializes every torrent once per refresh, like qBittorrent's WebAPI).
