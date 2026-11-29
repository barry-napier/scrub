import Foundation
import Testing
@testable import ScrubCore

/// The cleaner's tests delete for good only inside the fake home folder.
/// They never use the Bin, so nothing lands in the real Bin.
@Suite("Cleaner")
struct CleanerTests {
    let fixture: Fixture
    let log: RemovalLog

    init() throws {
        fixture = try Fixture()
        log = RemovalLog(folder: fixture.root.appending(path: "log"))
    }

    func cleaner(running: Set<String> = [], ignored: [URL] = []) -> Cleaner {
        Cleaner(
            guardian: SafetyGuard(layout: fixture.layout, ignoredPaths: ignored), log: log,
            isRunning: { running.contains($0) })
    }

    func item(_ url: URL, _ kind: ItemKind = .caches, owner: String? = nil) -> CleanItem {
        CleanItem(url: url, size: DiskSize.of(url), kind: kind, ownerBundleID: owner)
    }

    @Test("Removes allowed items and logs each one (S8)")
    func removesAndLogs() throws {
        let cache = try fixture.folder("Library/Caches/com.example.app")
        try fixture.file("Library/Caches/com.example.app/x.bin")
        let report = cleaner().clean([item(cache)], permanently: true)
        #expect(report.skipped.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: cache.path))
        let logged = log.all()
        #expect(logged.count == 1)
        #expect(logged[0].path == cache.path)
        #expect(logged[0].mode == .permanent)
        #expect(logged[0].size > 0)
    }

    @Test("S7: the safety rules are checked again at clean time")
    func recheck() throws {
        let cache = try fixture.folder("Library/Caches/com.example.app")
        let scanned = item(cache)
        // Added to the ignore list after the scan:
        let report = cleaner(ignored: [cache]).clean([scanned], permanently: true)
        #expect(report.removed.isEmpty)
        #expect(report.skipped.count == 1)
        #expect(FileManager.default.fileExists(atPath: cache.path))
    }

    @Test("S3/S4: a protected item is skipped even if it is handed to the cleaner")
    func protectedSkipped() throws {
        let keychain = try fixture.file("Library/Keychains/login.keychain-db")
        let report = cleaner().clean([item(keychain, .largeFile)], permanently: true)
        #expect(report.removed.isEmpty)
        #expect(FileManager.default.fileExists(atPath: keychain.path))
    }

    @Test("S5: never removes files of a running app")
    func runningApp() throws {
        let cache = try fixture.folder("Library/Caches/com.example.app")
        let report = cleaner(running: ["com.example.app"]).clean([item(cache, owner: "com.example.app")], permanently: true)
        #expect(report.removed.isEmpty)
        #expect(FileManager.default.fileExists(atPath: cache.path))
    }

    @Test("S1: items in the Bin need Delete Permanently")
    func binNeedsPermanent() throws {
        let inBin = try fixture.file(".Trash/old.txt")
        let report = cleaner().clean([item(inBin, .bin)], permanently: false)
        #expect(report.removed.isEmpty)
        #expect(FileManager.default.fileExists(atPath: inBin.path))
        let again = cleaner().clean([item(inBin, .bin)], permanently: true)
        #expect(again.removed.count == 1)
        #expect(!FileManager.default.fileExists(atPath: inBin.path))
    }

    @Test("S9: removing a link leaves what it points to")
    func link() throws {
        let target = try fixture.file("Documents/keep.txt")
        try fixture.folder("Library/Caches")
        let link = fixture.home.appending(path: "Library/Caches/link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let report = cleaner().clean([item(link)], permanently: true)
        #expect(report.removed.count == 1)
        #expect(FileManager.default.fileExists(atPath: target.path))
    }

    @Test("Restore puts the last clean back")
    func restore() throws {
        // Simulates a Bin move inside the fixture, so the real Bin is never used.
        let original = try fixture.file("Library/Caches/com.example.app/x.bin")
        let fakeBin = try fixture.folder("fake-bin", in: fixture.root)
        let binned = fakeBin.appending(path: "x.bin")
        try FileManager.default.moveItem(at: original, to: binned)
        log.append([RemovalRecord(batch: UUID(), path: original.path, size: 10, mode: .bin, binPath: binned.path)])

        let report = log.restoreLastClean()
        #expect(report.restored == [original.path])
        #expect(FileManager.default.fileExists(atPath: original.path))
        #expect(log.lastRestorableBatch().isEmpty)
    }
}
