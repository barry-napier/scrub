import Foundation

/// Decides whether Scrub may remove a path. The Cleaner asks it again for
/// every item immediately before removing it (safety rule S7), so nothing
/// that changed since the scan slips through.
///
/// The rules, in order:
/// - The path must exist, and only its parent folders are resolved. The item
///   itself is never followed, so a link is judged as a link (S9).
/// - Nothing in a system folder or protected by System Integrity Protection (S3).
/// - Only things inside the home folder, or app bundles in an Applications folder.
/// - Never the home folder, its top-level folders, or ~/Library's own folders.
/// - Never keychains, mail, messages, photo libraries, iCloud files,
///   password manager data, or Scrub's own removal log (S4).
/// - Never an Apple app (S6).
/// - Never anything on the person's ignore list, or a folder that holds it.
public struct SafetyGuard: Sendable {
    public enum Verdict: Equatable, Sendable {
        case allowed
        case blocked(String)

        public var isAllowed: Bool { self == .allowed }
        public var reason: String? {
            if case .blocked(let reason) = self { return reason }
            return nil
        }
    }

    public let layout: HomeLayout
    private let homePath: String?
    private let applicationPaths: [String]
    private let ignoredPaths: [String]

    public init(layout: HomeLayout, ignoredPaths: [URL] = []) {
        self.layout = layout
        homePath = Self.realPath(layout.home.path)
        applicationPaths = layout.applicationFolders.compactMap { Self.realPath($0.path) }
        self.ignoredPaths = ignoredPaths.compactMap { Self.canonical($0) ?? Self.realPath($0.path) }
    }

    /// Folders Scrub never touches outside the home folder.
    static let systemPrefixes = [
        "/System", "/usr", "/bin", "/sbin", "/private", "/Library", "/opt", "/cores",
        "/dev", "/etc", "/var", "/tmp", "/Volumes", "/Network",
    ]

    /// Paths inside the home folder that are never removed, nor anything in them.
    static let protectedInHome = [
        ".ssh", ".gnupg",
        "Library/Keychains",
        "Library/Mail",
        "Library/Messages",
        "Library/Mobile Documents",
        "Library/CloudStorage",
        "Library/Safari",
        "Library/Calendars",
        "Library/Accounts",
        "Library/Photos",
        "Library/Application Support/AddressBook",
        "Library/Application Support/com.apple.TCC",
        "Library/Application Support/1Password",
        "Library/Application Support/Bitwarden",
        "Library/Application Support/Scrub",
        "Library/Group Containers/2BUA8C4S2C.com.1password",
        "Library/Containers/com.bitwarden.desktop",
        "Library/Containers/com.apple.",
        "Library/Group Containers/group.com.apple.",
    ]

    public func check(_ url: URL, kind: ItemKind) -> Verdict {
        guard url.isFileURL, url.path.hasPrefix("/") else { return .blocked("Not a file on this Mac.") }
        guard let path = Self.canonical(url) else { return .blocked("It is no longer there.") }
        if path == "/" { return .blocked("This is the whole disk.") }

        let inHome = homePath.map { Self.isInside(path, $0) } ?? false
        let appFolder = applicationPaths.first { Self.isInside(path, $0) && path != $0 }

        if !inHome, appFolder == nil, Self.systemPrefixes.contains(where: { Self.isInside(path, $0) || path == $0 }) {
            return .blocked("It is part of macOS.")
        }
        if let flags = Self.fileFlags(path) {
            if flags & UInt32(SF_RESTRICTED) != 0 { return .blocked("macOS protects it.") }
            if flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE) != 0 { return .blocked("It is locked.") }
        }

        if let appFolder {
            // In an Applications folder, only whole app bundles may go.
            let relative = Self.components(of: path, under: appFolder)
            guard kind == .app, path.hasSuffix(".app"), relative.count <= 2,
                  !relative.dropLast().contains(where: { $0.hasSuffix(".app") }) else {
                return .blocked("Only whole apps are removed from the Applications folder.")
            }
            if let reason = appleAppReason(path) { return .blocked(reason) }
            return ignoreListVerdict(path)
        }

        guard inHome, let homePath else { return .blocked("It is outside the folders Scrub cleans.") }
        let relative = Self.components(of: path, under: homePath)
        if relative.isEmpty { return .blocked("This is your home folder.") }
        if relative.count == 1, Self.isRealDirectory(path) {
            return .blocked("It is one of your main folders.")
        }
        if relative.first == "Library", relative.count <= 2 {
            return .blocked("It is one of the Library's own folders.")
        }
        let relativePath = relative.joined(separator: "/")
        for protected in Self.protectedInHome {
            let matches = protected.hasSuffix(".")
                ? relativePath.hasPrefix(protected)
                : relativePath == protected || relativePath.hasPrefix(protected + "/")
            if matches { return .blocked("It holds personal data Scrub never removes.") }
        }
        if relative.contains(where: { $0.hasSuffix(".photoslibrary") || $0.hasSuffix(".photolibrary") }) {
            return .blocked("It is a photo library.")
        }
        if let last = relative.last, last.hasSuffix(".keychain") || last.hasSuffix(".keychain-db") {
            return .blocked("It is a keychain.")
        }
        if kind == .app, let reason = appleAppReason(path) { return .blocked(reason) }
        return ignoreListVerdict(path)
    }

    private func ignoreListVerdict(_ path: String) -> Verdict {
        for ignored in ignoredPaths {
            if Self.isInside(path, ignored) || path == ignored { return .blocked("It is on your ignore list.") }
            if Self.isInside(ignored, path) { return .blocked("It holds something on your ignore list.") }
        }
        return .allowed
    }

    private func appleAppReason(_ path: String) -> String? {
        let info = URL(fileURLWithPath: path).appending(path: "Contents/Info.plist")
        guard let plist = NSDictionary(contentsOf: info),
              let bundleID = plist["CFBundleIdentifier"] as? String else { return nil }
        return bundleID.hasPrefix("com.apple.") ? "Apple apps are part of macOS and cannot be removed." : nil
    }

    // MARK: - Paths

    /// The path with its parent folders resolved, but not the item itself.
    /// nil if the item does not exist.
    static func canonical(_ url: URL) -> String? {
        let standard = url.standardizedFileURL
        let name = standard.lastPathComponent
        guard !name.isEmpty, name != "/" else { return realPath(standard.path) }
        guard let parent = realPath(standard.deletingLastPathComponent().path) else { return nil }
        let path = parent == "/" ? "/" + name : parent + "/" + name
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return path
    }

    static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    static func isInside(_ path: String, _ folder: String) -> Bool {
        let folder = folder.hasSuffix("/") ? String(folder.dropLast()) : folder
        return path.hasPrefix(folder + "/")
    }

    static func components(of path: String, under folder: String) -> [String] {
        guard isInside(path, folder) else { return [] }
        return path.dropFirst(folder.count).split(separator: "/").map(String.init)
    }

    static func fileFlags(_ path: String) -> UInt32? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return info.st_flags
    }

    static func isRealDirectory(_ path: String) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        return (info.st_mode & S_IFMT) == S_IFDIR
    }
}
