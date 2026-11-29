import Foundation
@testable import ScrubCore

/// A fake home folder in a temporary folder. No test ever touches the real
/// home folder: every scanner and the cleaner get this layout instead.
final class Fixture {
    let root: URL
    let layout: HomeLayout

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "ScrubTests-\(UUID().uuidString)")
        let home = root.appending(path: "home")
        let apps = root.appending(path: "Applications")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        layout = HomeLayout(home: home, applicationFolders: [apps])
        precondition(!layout.home.path.hasPrefix(HomeLayout.current.home.path + "/Library"))
        precondition(layout.home.path != HomeLayout.current.home.path)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    var home: URL { layout.home }

    /// Writes a file of `bytes` bytes at a path relative to the fake home.
    @discardableResult
    func file(_ relative: String, bytes: Int = 8192, in base: URL? = nil) throws -> URL {
        let url = (base ?? home).appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x61, count: bytes).write(to: url)
        return url
    }

    @discardableResult
    func folder(_ relative: String, in base: URL? = nil) throws -> URL {
        let url = (base ?? home).appending(path: relative)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Makes a minimal app bundle in the fake Applications folder.
    @discardableResult
    func app(_ name: String, bundleID: String) throws -> URL {
        let url = layout.applicationFolders[0].appending(path: "\(name).app")
        try folder("Contents/MacOS", in: url)
        let info: NSDictionary = ["CFBundleIdentifier": bundleID, "CFBundleName": name]
        try info.write(to: url.appending(path: "Contents/Info.plist"))
        try file("Contents/MacOS/\(name)", bytes: 20_000, in: url)
        return url
    }
}
