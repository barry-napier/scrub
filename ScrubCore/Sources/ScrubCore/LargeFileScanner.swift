import Foundation

/// Finds big files in the home folder, with when each was last opened.
/// It skips ~/Library, hidden files, and the insides of bundles such as
/// apps and photo libraries.
public struct LargeFileScanner: Sendable {
    public let layout: HomeLayout
    /// Files smaller than this are not listed at all.
    public let minimumSize: Int64

    public init(layout: HomeLayout, minimumSize: Int64 = 10 * 1_000_000) {
        self.layout = layout
        self.minimumSize = minimumSize
    }

    static let keys: [URLResourceKey] = [
        .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey, .isDirectoryKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
        .contentAccessDateKey, .contentModificationDateKey,
    ]

    /// `progress` is called now and then with the number of files looked at.
    public func scan(progress: @Sendable (Int) -> Void = { _ in }) -> ScanResult {
        var result = ScanResult()
        let skipped = Set([layout.library.path, layout.bin.path, layout.home.appending(path: "Applications").path])
        var unreadable: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
            at: layout.home, includingPropertiesForKeys: Self.keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, _ in unreadable.append(url); return true })
        else { return result }

        var looked = 0
        for case let url as URL in enumerator {
            looked += 1
            if looked % 5000 == 0 {
                if Task.isCancelled { break }
                progress(looked)
            }
            if skipped.contains(url.standardizedFileURL.path) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? url.resourceValues(forKeys: Set(Self.keys)),
                  values.isRegularFile == true, values.isSymbolicLink != true, values.isPackage != true
            else { continue }
            let size = DiskSize.allocated(values)
            guard size >= minimumSize else { continue }
            let opened = [values.contentAccessDate, values.contentModificationDate].compactMap { $0 }.max()
            result.items.append(CleanItem(url: url, size: size, kind: .largeFile, lastOpened: opened))
        }
        result.unreadable = unreadable
        result.items.sort { $0.size > $1.size }
        return result
    }
}

/// Which large files to show: big ones, or old ones, or both.
public struct LargeFileFilter: Sendable, Equatable {
    public var minimumSize: Int64
    public var unopenedFor: TimeInterval

    public init(minimumSize: Int64 = 100 * 1_000_000, unopenedFor: TimeInterval = 365 * 24 * 3600) {
        self.minimumSize = minimumSize
        self.unopenedFor = unopenedFor
    }

    /// A file shows if it is over the size, or has not been opened for the period.
    public func includes(_ item: CleanItem, now: Date = Date()) -> Bool {
        if item.size >= minimumSize { return true }
        guard let opened = item.lastOpened else { return false }
        return now.timeIntervalSince(opened) >= unopenedFor
    }
}
