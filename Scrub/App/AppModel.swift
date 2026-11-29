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

    private var tasks: [Section: Task<Void, Never>] = [:]

    init(preferences: Preferences) {
        self.preferences = preferences
        log = RemovalLog(folder: HomeLayout.current.supportFolder)
        history = log.all()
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
        }
    }

    func scanLargeFiles() {
        guard !isScanning(.largeFiles) else { return }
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
        scanning.insert(.uninstaller)
        let scanner = AppScanner(layout: layout)
        tasks[.uninstaller] = Task {
            apps = await scanner.installedApps()
            scanning.remove(.uninstaller)
        }
    }

    func leftovers(for app: InstalledApp) async -> [CleanItem] {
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
            show(Toast(symbol: "arrow.uturn.backward.circle.fill", tint: .accentColor,
                       title: "Put back \(report.restored.count.counted("item"))",
                       detail: "Scan again to see them in the lists."))
        } else {
            show(Toast(symbol: "exclamationmark.triangle.fill", tint: .orange,
                       title: "Put back \(report.restored.count) of \(report.restored.count + report.failed.count)",
                       detail: report.failed.first.map { "\(($0.path as NSString).lastPathComponent): \($0.reason)" }))
        }
    }

    var canRestore: Bool { !log.lastRestorableBatch().isEmpty }
}
