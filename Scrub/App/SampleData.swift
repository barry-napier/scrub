#if DEBUG
import Foundation
import ScrubCore

/// Made-up data for screenshots (`-ScrubSampleData YES`), so pictures of the
/// app never show anyone's real apps, files or disk. Test builds only.
/// Every name here is invented.
enum SampleData {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "ScrubSampleData") }

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private static func item(_ path: String, _ size: Int64, _ kind: ItemKind, owner: String? = nil, daysAgo: Double? = nil) -> CleanItem {
        CleanItem(url: home.appending(path: path), size: size, kind: kind, ownerBundleID: owner,
                  lastOpened: daysAgo.map { Date().addingTimeInterval(-$0 * 86_400) })
    }

    static let disk = AppModel.DiskUsage(total: 494_380_000_000, available: 171_200_000_000)

    static var junk: [CleanItem] {
        [
            item("Library/Caches/com.orbitapp.browser", 1_212_000_000, .caches, owner: "com.orbitapp.browser"),
            item("Library/Caches/Tempo", 582_300_000, .caches),
            item("Library/Caches/com.paperboat.mail", 467_100_000, .caches, owner: "com.paperboat.mail"),
            item("Library/Caches/Homebrew", 238_600_000, .caches),
            item("Library/Caches/com.lumenapp.photos", 174_900_000, .caches, owner: "com.lumenapp.photos"),
            item("Library/Caches/Driftwood", 96_400_000, .caches),
            item("Library/Caches/org.swift.swiftpm", 63_200_000, .caches),
            item("Library/Logs/Fieldnotes", 12_400_000, .logs),
            item("Library/Logs/DiagnosticReports", 5_300_000, .logs),
            item("Library/Logs/com.tempoapp.helper", 2_100_000, .logs),
            item("Library/Developer/Xcode/DerivedData/Lumen-gxqakdfmrz", 2_410_000_000, .xcodeDerivedData),
            item("Library/Developer/Xcode/DerivedData/Orbit-bwhzpqtnse", 1_130_000_000, .xcodeDerivedData),
            item("Library/Application Support/MobileSync/Backup/00008110-001A2B3C4D5E6F70", 8_640_000_000, .iosBackups),
            item("Downloads/sample-dataset.zip.crdownload", 840_000_000, .incompleteDownloads),
            item(".Trash/Old Project Copy", 1_240_000_000, .bin),
        ]
    }

    static var largeFiles: [CleanItem] {
        [
            item("Documents/Images/Ubuntu 24.04 Desktop.iso", 5_820_000_000, .largeFile, daysAgo: 410),
            item("Movies/Holiday 2024.mov", 4_210_000_000, .largeFile, daysAgo: 300),
            item("Desktop/Design Assets Archive.zip", 3_400_000_000, .largeFile, daysAgo: 520),
            item("Movies/Screen Recording 2025-03-14.mov", 2_140_000_000, .largeFile, daysAgo: 260),
            item("Music/Podcast raw take 3.wav", 1_390_000_000, .largeFile, daysAgo: 95),
            item("Downloads/Photos export.zip", 980_000_000, .largeFile, daysAgo: 610),
            item("Documents/Old laptop backup.dmg", 760_000_000, .largeFile, daysAgo: 800),
            item("Downloads/Keynote talk draft.key", 240_000_000, .largeFile, daysAgo: 30),
        ]
    }

    static var apps: [InstalledApp] {
        func app(_ name: String, _ id: String, _ size: Int64, _ source: AppSource, used: Double?) -> InstalledApp {
            InstalledApp(url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name, bundleID: id,
                         version: "2.4.1", size: size, lastUsed: used.map { Date().addingTimeInterval(-$0 * 86_400) }, source: source)
        }
        return [
            app("Orbit Browser", "com.orbitapp.browser", 1_610_000_000, .other, used: 0),
            app("Lumen Photos", "com.lumenapp.photos", 1_220_000_000, .appStore, used: 12),
            app("Tempo", "com.tempoapp.tempo", 694_000_000, .other, used: 1),
            app("Paperboat Mail", "com.paperboat.mail", 611_000_000, .appStore, used: 0),
            app("Pages", "com.apple.iWork.Pages", 482_900_000, .apple, used: 40),
            app("Fieldnotes", "com.fieldnotes.app", 320_400_000, .other, used: 200),
            app("Driftwood", "com.driftwood.player", 210_700_000, .other, used: 380),
            app("Keynote", "com.apple.iWork.Keynote", 569_900_000, .apple, used: nil),
        ]
    }

    static func leftovers(for app: InstalledApp) -> [CleanItem] {
        let id = app.bundleID ?? "com.example.app"
        return [
            item("Library/Application Support/\(id)", 486_000_000, .appLeftover, owner: id),
            item("Library/Caches/\(id)", 212_000_000, .appLeftover, owner: id),
            item("Library/Preferences/\(id).plist", 29_000, .appLeftover, owner: id),
            item("Library/Saved Application State/\(id).savedState", 1_200_000, .appLeftover, owner: id),
            item("Library/Logs/\(app.name)", 3_400_000, .appLeftoverByName, owner: id),
        ]
    }
}
#endif
