import Foundation

/// Where things live for one user. Everything Scrub scans or cleans is found
/// through this, so tests can point it at a fake home folder and never touch
/// the real one.
public struct HomeLayout: Sendable, Equatable {
    public let home: URL
    /// Folders that hold installed apps.
    public let applicationFolders: [URL]

    public init(home: URL, applicationFolders: [URL]) {
        self.home = home.standardizedFileURL
        self.applicationFolders = applicationFolders.map(\.standardizedFileURL)
    }

    /// The real home folder of the person running Scrub.
    public static var current: HomeLayout {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return HomeLayout(
            home: home,
            applicationFolders: [URL(fileURLWithPath: "/Applications"), home.appending(path: "Applications")])
    }

    public var library: URL { home.appending(path: "Library") }
    public var caches: URL { library.appending(path: "Caches") }
    public var logs: URL { library.appending(path: "Logs") }
    public var bin: URL { home.appending(path: ".Trash") }
    public var downloads: URL { home.appending(path: "Downloads") }
    public var derivedData: URL { library.appending(path: "Developer/Xcode/DerivedData") }
    public var iosBackups: URL { library.appending(path: "Application Support/MobileSync/Backup") }
    public var supportFolder: URL { library.appending(path: "Application Support/Scrub") }
}
