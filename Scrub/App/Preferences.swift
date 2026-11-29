import Foundation
import ScrubCore

/// The person's settings, kept in UserDefaults on this Mac.
@MainActor
final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard
    private static let ignoredKey = "ignoredPaths"
    private static let minimumSizeKey = "largeFileMinimumMB"
    private static let unopenedDaysKey = "largeFileUnopenedDays"

    /// Paths Scrub never shows or removes (safety rule S7).
    @Published var ignoredPaths: [String] {
        didSet { defaults.set(ignoredPaths, forKey: Self.ignoredKey) }
    }
    @Published var largeFileMinimumMB: Int {
        didSet { defaults.set(largeFileMinimumMB, forKey: Self.minimumSizeKey) }
    }
    @Published var unopenedDays: Int {
        didSet { defaults.set(unopenedDays, forKey: Self.unopenedDaysKey) }
    }

    init() {
        ignoredPaths = defaults.stringArray(forKey: Self.ignoredKey) ?? []
        largeFileMinimumMB = defaults.object(forKey: Self.minimumSizeKey) == nil ? 100 : defaults.integer(forKey: Self.minimumSizeKey)
        unopenedDays = defaults.object(forKey: Self.unopenedDaysKey) == nil ? 365 : defaults.integer(forKey: Self.unopenedDaysKey)
    }

    var ignoredURLs: [URL] { ignoredPaths.map { URL(fileURLWithPath: $0) } }

    var largeFileFilter: LargeFileFilter {
        LargeFileFilter(
            minimumSize: Int64(largeFileMinimumMB) * 1_000_000,
            unopenedFor: TimeInterval(unopenedDays) * 24 * 3600)
    }

    func ignore(_ url: URL) {
        let path = url.standardizedFileURL.path
        if !ignoredPaths.contains(path) { ignoredPaths.append(path) }
    }

    func isIgnored(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return ignoredPaths.contains { path == $0 || path.hasPrefix($0 + "/") }
    }
}
