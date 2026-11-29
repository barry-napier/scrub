import Foundation

/// Space a file or folder takes on disk. Links count as nothing, and are
/// never followed, so a link to a big folder is not counted as that folder.
public enum DiskSize {
    static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
    ]

    public static func of(_ url: URL) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return 0 }
        if values.isSymbolicLink == true { return 0 }
        guard values.isDirectory == true else { return allocated(values) }

        var total: Int64 = 0
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true })
        else { return 0 }
        var count = 0
        for case let child as URL in enumerator {
            count += 1
            if count % 2000 == 0, Task.isCancelled { break }
            guard let values = try? child.resourceValues(forKeys: Set(keys)),
                  values.isSymbolicLink != true, values.isDirectory != true else { continue }
            total += allocated(values)
        }
        return total
    }

    static func allocated(_ values: URLResourceValues) -> Int64 {
        Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
    }
}

public extension Int64 {
    /// "1.2 GB", the way Finder writes sizes.
    var formattedSize: String {
        self == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}
