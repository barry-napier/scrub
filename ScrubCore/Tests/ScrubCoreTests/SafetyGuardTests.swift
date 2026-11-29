import Foundation
import Testing
@testable import ScrubCore

@Suite("Safety rules")
struct SafetyGuardTests {
    let fixture: Fixture
    let guardian: SafetyGuard

    init() throws {
        fixture = try Fixture()
        guardian = SafetyGuard(layout: fixture.layout)
    }

    @Test("S3: system folders are never allowed")
    func systemFolders() {
        for path in ["/System/Library", "/usr/bin/true", "/bin/ls", "/sbin/mount", "/Library/Preferences",
                     "/private/etc/hosts", "/etc/hosts", "/", "/var/log"] {
            let verdict = guardian.check(URL(fileURLWithPath: path), kind: .caches)
            #expect(!verdict.isAllowed, "\(path) should be blocked")
        }
    }

    @Test("S3: real files outside the home folder are blocked")
    func outsideHome() throws {
        let outside = try fixture.file("elsewhere/file.bin", in: fixture.root)
        #expect(!guardian.check(outside, kind: .largeFile).isAllowed)
    }

    @Test("A cache folder inside the home folder is allowed")
    func normalCache() throws {
        let cache = try fixture.folder("Library/Caches/com.example.app")
        #expect(guardian.check(cache, kind: .caches) == .allowed)
    }

    @Test("The home folder, its main folders and Library's own folders are blocked")
    func structure() throws {
        try fixture.folder("Documents")
        try fixture.folder("Library/Caches")
        #expect(!guardian.check(fixture.home, kind: .largeFile).isAllowed)
        #expect(!guardian.check(fixture.home.appending(path: "Documents"), kind: .largeFile).isAllowed)
        #expect(!guardian.check(fixture.home.appending(path: "Library"), kind: .caches).isAllowed)
        #expect(!guardian.check(fixture.home.appending(path: "Library/Caches"), kind: .caches).isAllowed)
    }

    @Test("A file sitting directly in the home folder is allowed")
    func fileInHome() throws {
        let file = try fixture.file("big.zip")
        #expect(guardian.check(file, kind: .largeFile) == .allowed)
    }

    @Test("S4: personal data is never allowed", arguments: [
        "Library/Keychains/login.keychain-db",
        "Library/Mail/V10/x.emlx",
        "Library/Messages/chat.db",
        "Library/Mobile Documents/com~apple~CloudDocs/a.txt",
        "Library/Application Support/1Password/data.sqlite",
        "Library/Group Containers/2BUA8C4S2C.com.1password/x",
        "Library/Containers/com.apple.Notes/Data/x",
        "Library/Application Support/Scrub/removals.jsonl",
        "Pictures/Photos Library.photoslibrary/database/Photos.sqlite",
        "Documents/old.keychain",
        ".ssh/id_ed25519",
    ])
    func personalData(path: String) throws {
        let url = try fixture.file(path)
        #expect(!guardian.check(url, kind: .largeFile).isAllowed, "\(path) should be blocked")
    }

    @Test("A missing path is blocked")
    func missing() {
        #expect(!guardian.check(fixture.home.appending(path: "Library/Caches/nope"), kind: .caches).isAllowed)
    }

    @Test("S9: a link is judged as itself, not as what it points to")
    func symlinkJudgedAsLink() throws {
        try fixture.folder("Library/Caches")
        let link = fixture.home.appending(path: "Library/Caches/sneaky")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/System/Library")
        #expect(guardian.check(link, kind: .caches) == .allowed)
        // A path that goes *through* a link is judged by where it really is.
        let through = link.appending(path: "Fonts")
        #expect(!guardian.check(through, kind: .caches).isAllowed)
    }

    @Test("Paths with .. are judged by where they really point")
    func dotDot() throws {
        try fixture.folder("Library/Caches/com.example.app")
        let tricky = URL(fileURLWithPath: fixture.home.path + "/Library/Caches/com.example.app/../../Keychains")
        try fixture.folder("Library/Keychains")
        #expect(!guardian.check(tricky, kind: .caches).isAllowed)
    }

    @Test("The ignore list blocks the path, what is in it, and folders that hold it")
    func ignoreList() throws {
        let keep = try fixture.folder("Library/Caches/com.keep.me")
        let inside = try fixture.file("Library/Caches/com.keep.me/a.db")
        let holder = try fixture.folder("Library/Application Support/Holder")
        let held = try fixture.file("Library/Application Support/Holder/precious.txt")
        let guardian = SafetyGuard(layout: fixture.layout, ignoredPaths: [keep, held])
        #expect(!guardian.check(keep, kind: .caches).isAllowed)
        #expect(!guardian.check(inside, kind: .caches).isAllowed)
        #expect(!guardian.check(holder, kind: .appLeftover).isAllowed)
    }

    @Test("Applications folder: only whole app bundles")
    func applications() throws {
        let app = try fixture.app("Thing", bundleID: "com.example.thing")
        #expect(guardian.check(app, kind: .app) == .allowed)
        #expect(!guardian.check(app, kind: .caches).isAllowed)
        #expect(!guardian.check(app.appending(path: "Contents/Info.plist"), kind: .app).isAllowed)
        let loose = try fixture.file("readme.txt", in: fixture.layout.applicationFolders[0])
        #expect(!guardian.check(loose, kind: .largeFile).isAllowed)
    }

    @Test("S6: Apple apps cannot be removed")
    func appleApps() throws {
        let app = try fixture.app("Notes", bundleID: "com.apple.Notes")
        #expect(!guardian.check(app, kind: .app).isAllowed)
        #expect(!guardian.check(URL(fileURLWithPath: "/System/Applications/Calculator.app"), kind: .app).isAllowed)
    }
}
