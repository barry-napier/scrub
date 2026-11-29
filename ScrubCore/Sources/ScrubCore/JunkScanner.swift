import Foundation

/// What a scan found, and the folders it could not read.
/// Folders it could not read usually need Full Disk Access.
public struct ScanResult: Sendable {
    public var items: [CleanItem]
    public var unreadable: [URL]

    public init(items: [CleanItem] = [], unreadable: [URL] = []) {
        self.items = items
        self.unreadable = unreadable
    }
}

/// Finds junk: app caches, logs, Xcode build files, device backups, the Bin
/// and unfinished downloads. Each item is one folder or file at the top of
/// its category, so the person sees "Spotify cache", not ten thousand files.
public struct JunkScanner: Sendable {
    public let layout: HomeLayout
    /// Scrub's own bundle ID. Its caches and logs are left alone.
    public let ownBundleID: String

    public init(layout: HomeLayout, ownBundleID: String = "com.barrynapier.scrub") {
        self.layout = layout
        self.ownBundleID = ownBundleID
    }

    static let downloadExtensions: Set<String> = ["download", "crdownload", "part", "partial", "opdownload"]

    public func scan() -> ScanResult {
        var result = ScanResult()
        let sources: [(URL, ItemKind)] = [
            (layout.caches, .caches),
            (layout.logs, .logs),
            (layout.derivedData, .xcodeDerivedData),
            (layout.iosBackups, .iosBackups),
            (layout.bin, .bin),
            (layout.downloads, .incompleteDownloads),
        ]
        for (folder, kind) in sources {
            if Task.isCancelled { break }
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            let children: [URL]
            do {
                children = try FileManager.default.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: DiskSize.keys, options: [])
            } catch {
                result.unreadable.append(folder)
                continue
            }
            for child in children.sorted(by: { $0.path < $1.path }) {
                if Task.isCancelled { break }
                guard include(child, kind: kind) else { continue }
                let size = DiskSize.of(child)
                guard size > 0 else { continue }
                result.items.append(CleanItem(url: child, size: size, kind: kind, ownerBundleID: owner(of: child, kind: kind)))
            }
        }
        return result
    }

    func include(_ url: URL, kind: ItemKind) -> Bool {
        let name = url.lastPathComponent
        switch kind {
        case .caches:
            // macOS's own caches belong to processes that are always running.
            return !name.hasPrefix("com.apple.") && name != "CloudKit" && name != "FamilyCircle"
                && name != ownBundleID && name != ".DS_Store"
        case .logs:
            return name != "Scrub" && name != ".DS_Store"
        case .incompleteDownloads:
            return Self.downloadExtensions.contains(url.pathExtension.lowercased())
        case .bin:
            return name != ".DS_Store"
        default:
            return name != ".DS_Store"
        }
    }

    /// A cache folder named like a bundle ID belongs to that app.
    func owner(of url: URL, kind: ItemKind) -> String? {
        guard kind == .caches || kind == .logs else { return nil }
        let name = url.lastPathComponent
        return Self.looksLikeBundleID(name) ? name : nil
    }

    static func looksLikeBundleID(_ name: String) -> Bool {
        let parts = name.split(separator: ".")
        return parts.count >= 2 && !name.contains(" ")
            && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } }
    }
}
