import CoreServices
import Foundation

public enum AppSource: String, Sendable {
    case appStore = "App Store"
    case apple = "Apple"
    case other = "Downloaded"
}

public struct InstalledApp: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let bundleID: String?
    public let version: String?
    public let size: Int64
    public let lastUsed: Date?
    public let source: AppSource

    /// Apple apps are part of macOS and cannot be removed (S6).
    public var isApple: Bool { source == .apple }

    public init(url: URL, name: String, bundleID: String?, version: String?, size: Int64, lastUsed: Date?, source: AppSource) {
        self.url = url
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.size = size
        self.lastUsed = lastUsed
        self.source = source
    }

    public var asItem: CleanItem {
        CleanItem(url: url, size: size, kind: .app, ownerBundleID: bundleID, lastOpened: lastUsed)
    }
}

/// Lists installed apps, and finds the files an app leaves in ~/Library.
public struct AppScanner: Sendable {
    public let layout: HomeLayout

    public init(layout: HomeLayout) {
        self.layout = layout
    }

    public func installedApps() async -> [InstalledApp] {
        let bundles = appBundles()
        return await withTaskGroup(of: InstalledApp?.self) { group in
            for url in bundles {
                group.addTask { Task.isCancelled ? nil : Self.describe(url) }
            }
            var apps: [InstalledApp] = []
            for await app in group {
                if let app { apps.append(app) }
            }
            return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    /// App bundles in the Applications folders, and one folder deeper
    /// (for example /Applications/Utilities).
    func appBundles() -> [URL] {
        var found: [URL] = []
        var seen = Set<String>()
        func add(_ url: URL) {
            let path = url.resolvingSymlinksInPath().path
            if seen.insert(path).inserted { found.append(url) }
        }
        for folder in layout.applicationFolders {
            let children = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles])) ?? []
            for child in children {
                if (try? child.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { continue }
                if child.pathExtension == "app" {
                    add(child)
                } else if (try? child.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    let inner = (try? FileManager.default.contentsOfDirectory(
                        at: child, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                    inner.filter { $0.pathExtension == "app" }.forEach(add)
                }
            }
        }
        return found
    }

    static func describe(_ url: URL) -> InstalledApp {
        let info = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist"))
        let bundleID = info?["CFBundleIdentifier"] as? String
        let name = (info?["CFBundleDisplayName"] as? String)
            ?? (info?["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let source: AppSource
        if bundleID?.hasPrefix("com.apple.") == true || url.path.hasPrefix("/System/") {
            source = .apple
        } else if FileManager.default.fileExists(atPath: url.appending(path: "Contents/_MASReceipt/receipt").path) {
            source = .appStore
        } else {
            source = .other
        }
        return InstalledApp(
            url: url, name: name, bundleID: bundleID,
            version: info?["CFBundleShortVersionString"] as? String,
            size: DiskSize.of(url), lastUsed: lastUsed(url), source: source)
    }

    static func lastUsed(_ url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    // MARK: - Leftovers

    /// Files in ~/Library that belong to `app`. Matches by bundle ID are
    /// ticked by default; matches by name only are shown but not ticked.
    public func leftovers(bundleID: String?, appName: String) -> [CleanItem] {
        let library = layout.library
        var results: [CleanItem] = []
        var seen = Set<String>()

        func scan(_ folder: String, kind: ItemKind, _ matches: (String) -> Bool) {
            let url = library.appending(path: folder)
            let children = (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: DiskSize.keys, options: [])) ?? []
            for child in children where matches(child.lastPathComponent) {
                guard seen.insert(child.path).inserted else { continue }
                results.append(CleanItem(url: child, size: DiskSize.of(child), kind: kind, ownerBundleID: bundleID))
            }
        }

        if let id = bundleID, !id.isEmpty {
            for folder in ["Application Support", "Caches", "Containers", "HTTPStorages", "WebKit",
                           "Logs", "Application Scripts"] {
                scan(folder, kind: .appLeftover) { $0 == id }
            }
            scan("Preferences", kind: .appLeftover) { $0 == "\(id).plist" }
            scan("Preferences/ByHost", kind: .appLeftover) { $0.hasPrefix("\(id).") && $0.hasSuffix(".plist") }
            scan("Saved Application State", kind: .appLeftover) { $0 == "\(id).savedState" }
            scan("Cookies", kind: .appLeftover) { $0 == "\(id).binarycookies" }
            scan("LaunchAgents", kind: .appLeftover) { $0 == "\(id).plist" || ($0.hasPrefix("\(id).") && $0.hasSuffix(".plist")) }
            scan("Group Containers", kind: .appLeftover) { $0 == "group.\(id)" || $0.hasSuffix(".\(id)") }
        }
        // A name is only trusted when it is distinctive enough.
        let name = appName.trimmingCharacters(in: .whitespaces)
        if name.count >= 4 {
            for folder in ["Application Support", "Caches", "Logs"] {
                scan(folder, kind: .appLeftoverByName) { $0.compare(name, options: .caseInsensitive) == .orderedSame }
            }
        }
        return results.sorted { $0.size > $1.size }
    }
}
