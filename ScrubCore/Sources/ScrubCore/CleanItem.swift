import Foundation

/// What kind of thing an item is. It decides whether the item is ticked
/// before the person looks, and whether it can go to the Bin.
public enum ItemKind: String, Sendable, CaseIterable, Codable {
    case caches
    case logs
    case xcodeDerivedData
    case iosBackups
    case bin
    case incompleteDownloads
    case largeFile
    case app
    case appLeftover
    /// A leftover matched only by the app's name, not its bundle ID.
    case appLeftoverByName

    public var title: String {
        switch self {
        case .caches: "App caches"
        case .logs: "Logs"
        case .xcodeDerivedData: "Xcode build files"
        case .iosBackups: "iPhone and iPad backups"
        case .bin: "Bin"
        case .incompleteDownloads: "Unfinished downloads"
        case .largeFile: "Large and old files"
        case .app: "App"
        case .appLeftover: "App files"
        case .appLeftoverByName: "Files with the app's name"
        }
    }

    public var explanation: String {
        switch self {
        case .caches: "Apps rebuild these when they need them."
        case .logs: "Records apps keep of what they did. Safe to remove."
        case .xcodeDerivedData: "Xcode rebuilds these the next time you build."
        case .iosBackups: "Old device backups. Check you do not need them first."
        case .bin: "Already in the Bin. Removing them is permanent."
        case .incompleteDownloads: "Downloads that never finished."
        case .largeFile: "Your own files. Check each one."
        case .app: "The app itself."
        case .appLeftover: "Settings, caches and support files of this app."
        case .appLeftoverByName: "Matched by name only. Check before removing."
        }
    }

    /// Only these are ticked before the person looks (safety rule S4).
    public var isKnownSafe: Bool {
        switch self {
        case .caches, .logs, .xcodeDerivedData, .incompleteDownloads, .app, .appLeftover: true
        case .iosBackups, .bin, .largeFile, .appLeftoverByName: false
        }
    }

    /// Items already in the Bin can only be removed for good.
    public var mustDeletePermanently: Bool { self == .bin }
}

/// One file or folder Scrub found and could remove.
public struct CleanItem: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    /// Space it takes on disk, in bytes.
    public let size: Int64
    public let kind: ItemKind
    /// The app this belongs to, when known. Never cleaned while that app runs (S5).
    public let ownerBundleID: String?
    public let lastOpened: Date?

    public init(url: URL, size: Int64, kind: ItemKind, ownerBundleID: String? = nil, lastOpened: Date? = nil) {
        self.url = url
        self.size = size
        self.kind = kind
        self.ownerBundleID = ownerBundleID
        self.lastOpened = lastOpened
    }

    public var name: String { url.lastPathComponent }
}

public extension Sequence where Element == CleanItem {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
}
