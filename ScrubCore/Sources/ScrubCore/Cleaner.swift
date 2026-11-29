import Foundation

public struct SkippedItem: Identifiable, Sendable {
    public var id: String { item.id }
    public let item: CleanItem
    public let reason: String

    public init(item: CleanItem, reason: String) {
        self.item = item
        self.reason = reason
    }
}

public struct CleanReport: Sendable {
    public var removed: [RemovalRecord] = []
    public var skipped: [SkippedItem] = []
    public var freed: Int64 { removed.reduce(0) { $0 + $1.size } }

    public init() {}
}

/// Removes items, one at a time. Each removal is a single move or delete of
/// one item, so a crash part-way leaves every item either fully there or
/// fully gone, never half an app.
public struct Cleaner: Sendable {
    public let guardian: SafetyGuard
    public let log: RemovalLog
    /// True while the app with this bundle ID is open (safety rule S5).
    public let isRunning: @Sendable (String) -> Bool
    private let fileManager: @Sendable () -> FileManager

    public init(guardian: SafetyGuard, log: RemovalLog, isRunning: @escaping @Sendable (String) -> Bool) {
        self.guardian = guardian
        self.log = log
        self.isRunning = isRunning
        fileManager = { FileManager.default }
    }

    /// Moves the items to the Bin, or deletes them for good when `permanently`
    /// is true. Items already in the Bin are only removed when `permanently`.
    public func clean(_ items: [CleanItem], permanently: Bool) -> CleanReport {
        var report = CleanReport()
        let batch = UUID()
        let fm = fileManager()
        let binPath = SafetyGuard.realPath(guardian.layout.bin.path)

        for item in items {
            if Task.isCancelled {
                report.skipped.append(SkippedItem(item: item, reason: "Stopped before this one."))
                continue
            }
            // Checked again now, not trusted from the scan (S7).
            let verdict = guardian.check(item.url, kind: item.kind)
            if let reason = verdict.reason {
                report.skipped.append(SkippedItem(item: item, reason: reason))
                continue
            }
            if let owner = item.ownerBundleID, isRunning(owner) {
                report.skipped.append(SkippedItem(item: item, reason: "Its app is open. Quit the app first."))
                continue
            }
            var inBin = false
            if let binPath, let path = SafetyGuard.canonical(item.url) {
                inBin = SafetyGuard.isInside(path, binPath)
            }
            if (inBin || item.kind.mustDeletePermanently) && !permanently {
                report.skipped.append(SkippedItem(item: item, reason: "It is already in the Bin. Only Delete Permanently removes it."))
                continue
            }
            do {
                if permanently {
                    // removeItem deletes a link itself, never what it points to (S9).
                    try fm.removeItem(at: item.url)
                    let record = RemovalRecord(batch: batch, path: item.url.path, size: item.size, mode: .permanent, binPath: nil)
                    report.removed.append(record)
                    log.append([record])
                } else {
                    var resulting: NSURL?
                    try fm.trashItem(at: item.url, resultingItemURL: &resulting)
                    let record = RemovalRecord(batch: batch, path: item.url.path, size: item.size, mode: .bin, binPath: resulting?.path)
                    report.removed.append(record)
                    log.append([record])
                }
            } catch {
                report.skipped.append(SkippedItem(item: item, reason: Self.describe(error)))
            }
        }
        return report
    }

    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain, ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError {
            return "macOS did not allow it. It may need Full Disk Access, or an admin password in Finder."
        }
        return ns.localizedDescription
    }
}
