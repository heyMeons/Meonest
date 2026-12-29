import Darwin
import Foundation

/// One recent-menu row: a display title plus the URL to open.
struct RecentMenuEntry {
    let title: String
    let url: URL
}

/// Reads an app's "Open Recent" documents, and Finder's recent folders — best-effort.
///
/// macOS stores each app's recent documents at
/// `~/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/<bundleID>.sfl4`
/// (newer systems `.sfl4`, older `.sfl3`/`.sfl2`/`.sfl`). The file is an
/// `NSKeyedArchiver` archive whose root dict has an `items` array; each item's
/// `Bookmark` (bookmark data) resolves to a real file URL.
///
/// Finder is special: it has no per-app `.sfl`; its "最近使用的文件夹" live in
/// `com.apple.finder` defaults under `FXRecentFolders` (array of `{name, file-bookmark}`).
///
/// None of this is a public/stable API (formats could change), so every step is
/// wrapped in `do/catch` and any failure returns `[]` — a bad archive must never
/// break the right-click menu. Verified on macOS 12+ (2026-06-26 spike).
enum RecentDocumentsReader {

    private static let sharedDir =
        ("~/Library/Application Support/com.apple.sharedfilelist" as NSString).expandingTildeInPath

    /// Defensive cap: archive decoding reads the whole file; real `.sfl` files are a few KB.
    private static let maxFileBytes = 1_000_000

    // MARK: - Per-app recent documents

    static func recentDocuments(for bundleID: String, maxCount: Int = 10) -> [URL] {
        let dir = URL(fileURLWithPath: sharedDir)
            .appendingPathComponent("com.apple.LSSharedFileList.ApplicationRecentDocuments")
        return parseSFL(in: dir, basename: bundleID, maxCount: maxCount, foldersOnly: false)
    }

    // MARK: - Finder recent folders

    /// Finder's recent folders. Primary source = `FXRecentFolders` (the actual Finder
    /// 「最近使用的文件夹」, with localized display names). Falls back to the global
    /// recent-documents list filtered to directories.
    static func recentFinderFolders(maxCount: Int = 12) -> [RecentMenuEntry] {
        if let fx = fxRecentFolders(maxCount: maxCount), !fx.isEmpty { return fx }
        let urls = parseSFL(in: URL(fileURLWithPath: sharedDir),
                            basename: "com.apple.LSSharedFileList.RecentDocuments",
                            maxCount: maxCount, foldersOnly: true)
        return urls.map { RecentMenuEntry(title: $0.lastPathComponent, url: $0) }
    }

    private static func fxRecentFolders(maxCount: Int) -> [RecentMenuEntry]? {
        guard maxCount > 0,
              let defaults = UserDefaults(suiteName: "com.apple.finder"),
              let arr = defaults.array(forKey: "FXRecentFolders") else { return nil }
        var seen = Set<String>()
        var out: [RecentMenuEntry] = []
        for case let entry as [String: Any] in arr {
            guard let bm = entry["file-bookmark"] as? Data,
                  let meta = bookmarkMetadata(from: bm, requireDirectory: true) else { continue }
            let key = meta.url.standardizedFileURL.path
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            let title = (entry["name"] as? String) ?? meta.displayName ?? meta.url.lastPathComponent
            out.append(RecentMenuEntry(title: title, url: meta.url))
            if out.count >= maxCount { break }
        }
        return out
    }

    // MARK: - Shared .sfl parsing

    private static func parseSFL(in dir: URL, basename: String, maxCount: Int, foldersOnly: Bool) -> [URL] {
        guard maxCount > 0 else { return [] }
        var fileURL: URL?
        let candidateBasenames = basename == basename.lowercased()
            ? [basename]
            : [basename, basename.lowercased()]
        outer: for name in candidateBasenames {
            for ext in ["sfl4", "sfl3", "sfl2", "sfl"] {
                let candidate = dir.appendingPathComponent("\(name).\(ext)")
                var st = Darwin.stat()
                if Darwin.lstat(candidate.path, &st) == 0 {
                    if st.st_size <= off_t(maxFileBytes) {
                        fileURL = candidate
                    }
                    break outer
                }
            }
        }
        guard let f = fileURL else { return [] }

        do {
            let data = try Data(contentsOf: f)
            let classes: [AnyClass] = [
                NSDictionary.self, NSArray.self, NSData.self,
                NSString.self, NSNumber.self, NSDate.self,
                NSURL.self, NSUUID.self, NSNull.self, NSSet.self
            ]
            guard let root = try NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: data) as? NSDictionary,
                  let items = root["items"] as? NSArray else { return [] }

            var seen = Set<String>()
            var result: [URL] = []
            for case let item as NSDictionary in items {
                guard let bm = item["Bookmark"] as? Data,
                      let meta = bookmarkMetadata(from: bm, requireDirectory: foldersOnly) else { continue }
                let key = meta.url.standardizedFileURL.path
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                result.append(meta.url)
                if result.count >= maxCount { break }
            }
            return result
        } catch {
            return []
        }
    }

    // MARK: - Helpers

    private struct BookmarkMetadata {
        let url: URL
        let displayName: String?
    }

    /// Extracts path/name/directory status directly from bookmark bytes via
    /// `NSURL.resourceValues(forKeys:fromBookmarkData:)` without triggering SMB/NFS/automount `stat()`
    /// on the main thread. For local startup-volume paths outside mount roots, uses non-following
    /// `lstat` only to drop deleted local files without traversing symlinks onto network mounts.
    private static func bookmarkMetadata(from bookmark: Data, requireDirectory: Bool) -> BookmarkMetadata? {
        let keys: [URLResourceKey] = [
            .pathKey,
            .nameKey,
            .localizedNameKey,
            .isDirectoryKey,
            .volumeURLKey
        ]
        guard let values = NSURL.resourceValues(forKeys: keys, fromBookmarkData: bookmark),
              let path = values[.pathKey] as? String,
              !path.isEmpty else {
            return nil
        }

        let bookmarkIsDir = (values[.isDirectoryKey] as? NSNumber)?.boolValue
        let volumeURL = values[.volumeURLKey] as? URL
        let isExternalOrMount = isNetworkOrAutomountPath(path)
            || (volumeURL != nil && volumeURL?.path != "/")

        var effectiveIsDirectory = bookmarkIsDir ?? false
        if !isExternalOrMount {
            var st = Darwin.stat()
            guard Darwin.lstat(path, &st) == 0 else {
                return nil
            }
            if bookmarkIsDir == nil {
                effectiveIsDirectory = (st.st_mode & S_IFMT) == S_IFDIR
            }
        }

        if requireDirectory && !effectiveIsDirectory {
            return nil
        }

        let displayName = (values[.localizedNameKey] as? String)
            ?? (values[.nameKey] as? String)
        let url = URL(fileURLWithPath: path, isDirectory: effectiveIsDirectory)
        return BookmarkMetadata(url: url, displayName: displayName)
    }

    private static func isNetworkOrAutomountPath(_ path: String) -> Bool {
        let normalized: String
        if path.hasPrefix("/System/Volumes/Data/") {
            normalized = String(path.dropFirst("/System/Volumes/Data".count))
        } else {
            normalized = path
        }
        let prefixes = ["/Volumes", "/net", "/Network", "/hosts", "/private/var/autofs"]
        return prefixes.contains { normalized == $0 || normalized.hasPrefix($0 + "/") }
    }
}
