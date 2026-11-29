import Foundation

public enum RemovalMode: String, Codable, Sendable {
    /// Moved to the Bin. It can be put back.
    case bin
    /// Gone for good.
    case permanent
}

/// One thing Scrub removed (safety rule S8).
public struct RemovalRecord: Codable, Identifiable, Sendable, Hashable {
    public let id: UUID
    /// All items removed in one clean share a batch.
    public let batch: UUID
    public let date: Date
    public let path: String
    public let size: Int64
    public let mode: RemovalMode
    /// Where it went in the Bin, when it went there.
    public let binPath: String?
    public var restored: Bool

    public init(batch: UUID, date: Date = Date(), path: String, size: Int64, mode: RemovalMode, binPath: String?) {
        id = UUID()
        self.batch = batch
        self.date = date
        self.path = path
        self.size = size
        self.mode = mode
        self.binPath = binPath
        restored = false
    }
}

public struct RestoreReport: Sendable {
    public var restored: [String] = []
    public var failed: [(path: String, reason: String)] = []
}

/// A local log of every removal, one JSON record per line, in
/// ~/Library/Application Support/Scrub. It never leaves the Mac.
public final class RemovalLog: @unchecked Sendable {
    public let fileURL: URL
    private let lock = NSLock()

    public init(folder: URL) {
        fileURL = folder.appending(path: "removals.jsonl")
    }

    public func append(_ records: [RemovalRecord]) {
        guard !records.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var data = Data()
        for record in records {
            guard let line = try? encoder.encode(record) else { continue }
            data.append(line)
            data.append(0x0A)
        }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// Every record, newest first. A later line for the same record wins.
    public func all() -> [RemovalRecord] {
        lock.lock()
        defer { lock.unlock() }
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var byID: [UUID: RemovalRecord] = [:]
        var order: [UUID] = []
        for line in text.split(separator: "\n") {
            guard let record = try? decoder.decode(RemovalRecord.self, from: Data(line.utf8)) else { continue }
            if byID[record.id] == nil { order.append(record.id) }
            byID[record.id] = record
        }
        return order.compactMap { byID[$0] }.reversed()
    }

    /// The newest clean that still has items in the Bin to put back.
    public func lastRestorableBatch() -> [RemovalRecord] {
        let records = all()
        guard let batch = records.first(where: { $0.mode == .bin && !$0.restored })?.batch else { return [] }
        return records.filter { $0.batch == batch && $0.mode == .bin && !$0.restored }
    }

    /// Moves the newest clean's items back from the Bin to where they were.
    public func restoreLastClean() -> RestoreReport {
        var report = RestoreReport()
        var updated: [RemovalRecord] = []
        let fm = FileManager.default
        for var record in lastRestorableBatch() {
            guard let binPath = record.binPath, fm.fileExists(atPath: binPath) else {
                report.failed.append((record.path, "It is no longer in the Bin."))
                continue
            }
            guard !fm.fileExists(atPath: record.path) else {
                report.failed.append((record.path, "Something with the same name is there now."))
                continue
            }
            do {
                let destination = URL(fileURLWithPath: record.path)
                try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.moveItem(at: URL(fileURLWithPath: binPath), to: destination)
                record.restored = true
                updated.append(record)
                report.restored.append(record.path)
            } catch {
                report.failed.append((record.path, error.localizedDescription))
            }
        }
        append(updated)
        return report
    }
}
