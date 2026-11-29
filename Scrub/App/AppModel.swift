import AppKit
import ScrubCore
import SwiftUI

/// A clean waiting for the person to confirm it in the preview (safety rule S2).
struct CleanRequest: Identifiable {
    let id = UUID()
    let title: String
    let items: [CleanItem]
}

/// Runs scanning and cleaning work off the main thread. It stays part of the
/// task that called it, so stopping that task stops this work too.
@concurrent
func background<T: Sendable>(_ work: @Sendable () -> T) async -> T {
    work()
}

/// Everything the windows show: scan results, what is ticked, and the
/// clean in progress. Scans run in the background and can be stopped.
final class AppModel: ObservableObject {
    enum Section: String, Hashable, CaseIterable, Identifiable {
        case smartScan, junk, largeFiles, uninstaller, history
        var id: String { rawValue }

        var title: String {
            switch self {
            case .smartScan: "Smart Scan"
            case .junk: "Junk"
            case .largeFiles: "Large & Old Files"
            case .uninstaller: "Uninstaller"
            case .history: "History"
            }
        }

        var symbol: String {
            switch self {
            case .smartScan: "sparkles"
            case .junk: "trash"
            case .largeFiles: "doc.text.magnifyingglass"
            case .uninstaller: "xmark.app"
            case .history: "clock.arrow.circlepath"
            }
        }
    }

    let preferences: Preferences
    let layout = HomeLayout.current
    let log: RemovalLog

    @Published var section: Section? = .smartScan
    @Published var hasFullDiskAccess = SystemAccess.hasFullDiskAccess

    @Published var junk: [CleanItem]?
    @Published var largeFiles: [CleanItem]?
    @Published var apps: [InstalledApp]?
    @Published var unreadable: [URL] = []
    @Published var scanning: Set<Section> = []
    @Published var largeFilesLooked = 0

    /// Ticked items, by path.
    @Published var selected: Set<String> = []

    @Published var pendingClean: CleanRequest?
    @Published var isCleaning = false
    @Published var lastReport: CleanReport?
    @Published var history: [RemovalRecord] = []
    @Published var toast: Toast?
    @Published var disk: DiskUsage?
    /// Which kind of junk the Junk section shows; nil shows all.
    @Published var junkFilter: ItemKind?

    private var tasks: [Section: Task<Void, Never>] = [:]

    init(preferences: Preferences) {
        self.preferences = preferences
        log = RemovalLog(folder: HomeLayout.current.supportFolder)
        history = log.all()
        refreshDisk()
        #if DEBUG
        // For screenshots: `-ScrubSection junk -ScrubAutoScan YES`. Scanning only reads.
        if let name = UserDefaults.standard.string(forKey: "ScrubSection") { section = Section(rawValue: name) }
        if UserDefaults.standard.bool(forKey: "ScrubAutoScan") { Task { smartScan() } }
        // Made-up history, in memory only, to check the History chart.
        if UserDefaults.standard.bool(forKey: "ScrubDemoHistory") {
            let sizes: [Int64] = [0, 1_200_000_000, 450_000_000, 0, 2_800_000_000, 900_000_000, 300_000_000, 3_600_000_000]
            history = sizes.enumerated().flatMap { week, size -> [RemovalRecord] in
                guard size > 0, let date = Calendar.current.date(byAdding: .day, value: -7 * (7 - week), to: Date()) else { return [] }
                return [RemovalRecord(batch: UUID(), date: date, path: FileManager.default.homeDirectoryForCurrentUser.appending(path: ["Library/Caches/com.orbitapp.browser", "Library/Developer/Xcode/DerivedData/Lumen-gxqakdfmrz", "Library/Caches/Tempo", "Downloads/sample-dataset.zip", "Library/Logs/DiagnosticReports", "Library/Caches/Homebrew", "Movies/Screen Recording 2025-01-09.mov", ".Trash/Old Project Copy"][week]).path, size: size,
                                      mode: week % 3 == 0 ? .permanent : .bin, binPath: nil)]
            }.reversed()
        }
        let args = UserDefaults.standard
        junkFilter = args.string(forKey: "ScrubJunkFilter").flatMap(ItemKind.init(rawValue:))
        debugPickApp = args.string(forKey: "ScrubPickApp")
        if args.bool(forKey: "ScrubShowToast") {
            Task { show(Toast(title: "Freed 3.64 GB", detail: "120 items moved to the Bin.", actionTitle: "Put Back", action: {})) }
        }
        if args.bool(forKey: "ScrubShowReport") {
            let item = { (name: String, size: Int64) in
                CleanItem(url: URL(fileURLWithPath: "/Users/demo/Library/Caches/\(name)"), size: size, kind: .caches)
            }
            var report = CleanReport()
            report.removed = [RemovalRecord(batch: UUID(), path: "/demo/a", size: 2_400_000_000, mode: .bin, binPath: nil)]
            report.skipped = [
                SkippedItem(item: item("com.tinyspeck.slackmacgap", 412_000_000), reason: "Its app is open. Quit the app first."),
                SkippedItem(item: item("Q3 Board Deck — FINAL (revised) v12 [approved by legal] with a very long name.pdf", 88_000_000),
                            reason: "macOS did not allow it. It may need Full Disk Access, or an admin password in Finder."),
            ]
            Task { lastReport = report }
        }
        if args.bool(forKey: "ScrubShowSettings") {
            Task {
                try? await Task.sleep(for: .seconds(1))
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
        }
        #endif
    }

    #if DEBUG
    /// Screenshot aid: the app the Uninstaller picks once apps are listed.
    var debugPickApp: String?
    #endif

    struct DiskUsage: Equatable {
        let total: Int64
        let available: Int64
        var used: Int64 { max(total - available, 0) }
    }

    /// Size and free space of the disk that holds the home folder.
    func refreshDisk() {
        #if DEBUG
        if SampleData.isOn { disk = SampleData.disk; return }
        #endif
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? layout.home.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage else { return }
        disk = DiskUsage(total: Int64(total), available: available)
    }

    /// Space freed per week, for the last `weeks` weeks, oldest first.
    /// Cleans that were put back do not count.
    func freedPerWeek(weeks: Int = 8) -> [(start: Date, value: Int64)] {
        let calendar = Calendar.current
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return [] }
        let starts = (0..<weeks).reversed().compactMap { calendar.date(byAdding: .weekOfYear, value: -$0, to: thisWeek) }
        var totals = Dictionary(uniqueKeysWithValues: starts.map { ($0, Int64(0)) })
        for record in history where !record.restored {
            guard let start = calendar.dateInterval(of: .weekOfYear, for: record.date)?.start,
                  totals[start] != nil else { continue }
            totals[start, default: 0] += record.size
        }
        return starts.map { ($0, totals[$0] ?? 0) }
    }

    var guardian: SafetyGuard {
        SafetyGuard(layout: layout, ignoredPaths: preferences.ignoredURLs)
    }

    func refreshAccess() {
        hasFullDiskAccess = SystemAccess.hasFullDiskAccess
    }

    // MARK: - Scans

    func isScanning(_ section: Section) -> Bool { scanning.contains(section) }

    func stop(_ section: Section) {
        if section == .smartScan {
            tasks[.junk]?.cancel()
            tasks[.largeFiles]?.cancel()
        }
        tasks[section]?.cancel()
    }

    /// Smart Scan: junk and large files together (F1.1).
    func smartScan() {
        guard !isScanning(.smartScan) else { return }
        refreshDisk()
        scanning.insert(.smartScan)
        scanJunk()
        scanLargeFiles()
        let parts = [tasks[.junk], tasks[.largeFiles]].compactMap { $0 }
        tasks[.smartScan] = Task {
            for part in parts { await part.value }
            scanning.remove(.smartScan)
        }
    }

    func scanJunk() {
        guard !isScanning(.junk) else { return }
        #if DEBUG
        if SampleData.isOn {
            junk = SampleData.junk
            for item in SampleData.junk where item.kind.isKnownSafe { selected.insert(item.id) }
            if UserDefaults.standard.bool(forKey: "ScrubShowPreview") { requestClean(selectedJunk, title: "Clean junk") }
            return
        }
        #endif
        scanning.insert(.junk)
        let scanner = JunkScanner(layout: layout)
        tasks[.junk] = Task {
            let result = await background { scanner.scan() }
            let visible = result.items.filter { !preferences.isIgnored($0.url) }
            junk = visible
            // Only known-safe kinds are ticked for the person (S4), and never
            // the files of an app that is open (S5).
            for item in visible where item.kind.isKnownSafe && !(item.ownerBundleID.map(SystemAccess.isRunning) ?? false) {
                selected.insert(item.id)
            }
            noteUnreadable(result.unreadable)
            scanning.remove(.junk)
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "ScrubShowPreview") {
                requestClean(Array(selectedJunk.prefix(40)), title: "Clean junk")
            }
            #endif
        }
    }

    func scanLargeFiles() {
        guard !isScanning(.largeFiles) else { return }
        #if DEBUG
        if SampleData.isOn { largeFiles = SampleData.largeFiles; return }
        #endif
        scanning.insert(.largeFiles)
        largeFilesLooked = 0
        let scanner = LargeFileScanner(layout: layout)
        tasks[.largeFiles] = Task { [weak self] in
            let result = await background {
                scanner.scan { count in Task { @MainActor in self?.largeFilesLooked = count } }
            }
            guard let self else { return }
            largeFiles = result.items.filter { !preferences.isIgnored($0.url) }
            noteUnreadable(result.unreadable)
            scanning.remove(.largeFiles)
        }
    }

    func scanApps() {
        guard !isScanning(.uninstaller) else { return }
        #if DEBUG
        if SampleData.isOn { apps = SampleData.apps; return }
        #endif
        scanning.insert(.uninstaller)
        let scanner = AppScanner(layout: layout)
        tasks[.uninstaller] = Task {
            apps = await scanner.installedApps()
            scanning.remove(.uninstaller)
        }
    }

    func leftovers(for app: InstalledApp) async -> [CleanItem] {
        #if DEBUG
        if SampleData.isOn { return SampleData.leftovers(for: app) }
        #endif
        let scanner = AppScanner(layout: layout)
        let found = await background {
            scanner.leftovers(bundleID: app.bundleID, appName: app.name)
        }
        return found.filter { !preferences.isIgnored($0.url) }
    }

    private func noteUnreadable(_ urls: [URL]) {
        let known = Set(unreadable)
        unreadable += urls.filter { !known.contains($0) }
    }

    // MARK: - Ticks

    func isSelected(_ item: CleanItem) -> Bool { selected.contains(item.id) }

    func binding(for item: CleanItem) -> Binding<Bool> {
        Binding(
            get: { self.selected.contains(item.id) },
            set: { on in
                if on { self.selected.insert(item.id) } else { self.selected.remove(item.id) }
            })
    }

    func setSelected(_ items: [CleanItem], _ on: Bool) {
        for item in items {
            if on { selected.insert(item.id) } else { selected.remove(item.id) }
        }
    }

    var selectedJunk: [CleanItem] { (junk ?? []).filter(isSelected) }

    // MARK: - Cleaning

    /// Opens the preview. Nothing is removed until the person confirms it.
    func requestClean(_ items: [CleanItem], title: String) {
        guard !items.isEmpty else { return }
        pendingClean = CleanRequest(title: title, items: items)
    }

    func clean(_ request: CleanRequest, permanently: Bool) {
        pendingClean = nil
        withAnimation(Motion.enter) { isCleaning = true }
        let cleaner = Cleaner(guardian: guardian, log: log, isRunning: { id in
            // NSRunningApplication is safe to ask from any thread.
            !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
        })
        let items = request.items
        Task {
            let report = await background { cleaner.clean(items, permanently: permanently) }
            let removed = Set(report.removed.map(\.path))
            // Removed rows leave, and the rest close the gap, in one motion.
            withAnimation(Motion.spring) {
                junk = junk?.filter { !removed.contains($0.url.path) }
                largeFiles = largeFiles?.filter { !removed.contains($0.url.path) }
                apps = apps?.filter { !removed.contains($0.url.path) }
                selected.subtract(removed)
                isCleaning = false
            }
            history = log.all()
            refreshDisk()
            if report.skipped.isEmpty {
                showFreed(report, permanently: permanently)
            } else {
                lastReport = report
            }
        }
    }

    /// The quiet success path: a toast, with Put Back when the items went to the Bin.
    private func showFreed(_ report: CleanReport, permanently: Bool) {
        show(Toast(
            title: "Freed \(report.freed.formattedSize)",
            detail: permanently
                ? "\(report.removed.count.counted("item")) deleted for good."
                : "\(report.removed.count.counted("item")) moved to the Bin.",
            actionTitle: permanently ? nil : "Put Back",
            action: permanently ? nil : { [weak self] in self?.putBack() }))
    }

    func show(_ toast: Toast) {
        withAnimation(Motion.toast) { self.toast = toast }
    }

    func dismissToast(_ toast: Toast) {
        guard self.toast == toast else { return }
        withAnimation(Motion.toast) { self.toast = nil }
    }

    /// Puts the last clean back, and says how it went.
    func putBack() {
        let report = log.restoreLastClean()
        history = log.all()
        if report.failed.isEmpty {
            show(Toast(symbol: "arrow.uturn.backward.circle.fill", tint: Theme.accentInk,
                       title: "Put back \(report.restored.count.counted("item"))",
                       detail: "Scan again to see them in the lists."))
        } else {
            show(Toast(symbol: "exclamationmark.triangle.fill", tint: Theme.warning,
                       title: "Put back \(report.restored.count) of \(report.restored.count + report.failed.count)",
                       detail: report.failed.first.map { "\(($0.path as NSString).lastPathComponent): \($0.reason)" }))
        }
    }

    var canRestore: Bool { !log.lastRestorableBatch().isEmpty }
}
