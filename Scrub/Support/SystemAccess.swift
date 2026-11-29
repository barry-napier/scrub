import AppKit

/// Full Disk Access, and the apps that are open.
enum SystemAccess {
    /// True when Scrub can read folders macOS keeps private. Reading the
    /// privacy database is the usual test: only Full Disk Access allows it.
    static var hasFullDiskAccess: Bool {
        let probe = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/com.apple.TCC/TCC.db")
        guard let handle = try? FileHandle(forReadingFrom: probe) else { return false }
        try? handle.close()
        return true
    }

    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    static func runningApps(_ bundleIDs: Set<String>) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { app in
            app.bundleIdentifier.map(bundleIDs.contains) ?? false
        }
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
