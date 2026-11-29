import Foundation
import Testing
@testable import ScrubCore

@Suite("Scanners")
struct ScannerTests {
    let fixture: Fixture

    init() throws {
        fixture = try Fixture()
    }

    @Test("Junk: finds caches, logs, build files and unfinished downloads; skips macOS caches")
    func junk() throws {
        try fixture.file("Library/Caches/com.example.app/data.bin")
        try fixture.file("Library/Caches/com.apple.Safari/data.bin")
        try fixture.file("Library/Logs/Example/run.log")
        try fixture.file("Library/Developer/Xcode/DerivedData/Proj-abc/Build/x.o")
        try fixture.file("Downloads/movie.mp4.crdownload")
        try fixture.file("Downloads/finished.mp4")
        try fixture.file(".Trash/old.txt")

        let result = JunkScanner(layout: fixture.layout).scan()
        let names = Set(result.items.map(\.name))
        #expect(names.contains("com.example.app"))
        #expect(!names.contains("com.apple.Safari"))
        #expect(names.contains("Example"))
        #expect(names.contains("Proj-abc"))
        #expect(names.contains("movie.mp4.crdownload"))
        #expect(!names.contains("finished.mp4"))
        #expect(names.contains("old.txt"))

        let cache = try #require(result.items.first { $0.name == "com.example.app" })
        #expect(cache.ownerBundleID == "com.example.app")
        #expect(cache.kind.isKnownSafe)
        let bin = try #require(result.items.first { $0.name == "old.txt" })
        #expect(!bin.kind.isKnownSafe)
    }

    @Test("Large files: lists big files, skips Library and small files")
    func largeFiles() throws {
        try fixture.file("Movies/big.mov", bytes: 3_000_000)
        try fixture.file("Movies/small.mov", bytes: 10_000)
        try fixture.file("Library/Caches/huge.bin", bytes: 3_000_000)
        let result = LargeFileScanner(layout: fixture.layout, minimumSize: 1_000_000).scan()
        #expect(result.items.map(\.name) == ["big.mov"])
        #expect(result.items.allSatisfy { !$0.kind.isKnownSafe })
    }

    @Test("Large file filter: big or unopened for a long time")
    func filter() {
        let now = Date()
        let filter = LargeFileFilter(minimumSize: 100, unopenedFor: 1000)
        let big = CleanItem(url: URL(fileURLWithPath: "/a"), size: 200, kind: .largeFile, lastOpened: now)
        let old = CleanItem(url: URL(fileURLWithPath: "/b"), size: 10, kind: .largeFile, lastOpened: now - 2000)
        let neither = CleanItem(url: URL(fileURLWithPath: "/c"), size: 10, kind: .largeFile, lastOpened: now)
        #expect(filter.includes(big, now: now))
        #expect(filter.includes(old, now: now))
        #expect(!filter.includes(neither, now: now))
    }

    @Test("Leftovers: exact bundle ID matches are ticked; name matches are not; near names never match")
    func leftovers() throws {
        let id = "com.example.thing"
        try fixture.file("Library/Application Support/\(id)/db.sqlite")
        try fixture.file("Library/Caches/\(id)/c.bin")
        try fixture.file("Library/Preferences/\(id).plist")
        try fixture.file("Library/Preferences/\(id).helper.plist")
        try fixture.file("Library/Containers/\(id)/Data/x")
        try fixture.file("Library/Saved Application State/\(id).savedState/w.data")
        try fixture.file("Library/LaunchAgents/\(id).updater.plist")
        try fixture.file("Library/Group Containers/ABCDE12345.\(id)/x")
        try fixture.file("Library/Application Support/Thing/x")
        // Must never match:
        try fixture.file("Library/Application Support/\(id)2/x")
        try fixture.file("Library/Application Support/com.example.thingamajig/x")
        try fixture.file("Library/Application Support/Things/x")
        try fixture.file("Library/Preferences/com.example.plist")

        let found = AppScanner(layout: fixture.layout).leftovers(bundleID: id, appName: "Thing")
        let names = Set(found.map(\.name))
        #expect(names == [
            id, "\(id).plist", "\(id).savedState", "\(id).updater.plist", "ABCDE12345.\(id)", "Thing",
        ])
        #expect(found.filter { $0.name == id }.count == 3)  // Application Support, Caches, Containers
        let byName = try #require(found.first { $0.name == "Thing" })
        #expect(byName.kind == .appLeftoverByName)
        #expect(!byName.kind.isKnownSafe)
    }

    @Test("Short app names are never matched by name")
    func shortNames() throws {
        try fixture.file("Library/Application Support/Arc/x")
        let found = AppScanner(layout: fixture.layout).leftovers(bundleID: nil, appName: "Arc")
        #expect(found.isEmpty)
    }

    @Test("Installed apps: name, bundle ID and source")
    func installedApps() async throws {
        try fixture.app("Thing", bundleID: "com.example.thing")
        try fixture.app("Notes", bundleID: "com.apple.Notes")
        let apps = await AppScanner(layout: fixture.layout).installedApps()
        #expect(apps.map(\.name) == ["Notes", "Thing"])
        #expect(apps.first { $0.name == "Notes" }?.isApple == true)
        #expect(apps.first { $0.name == "Thing" }?.source == .other)
        #expect((apps.first { $0.name == "Thing" }?.size ?? 0) > 0)
    }
}
