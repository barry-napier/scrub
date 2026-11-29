import Sparkle
import SwiftUI

@main
struct ScrubApp: App {
    @StateObject private var preferences: Preferences
    @StateObject private var model: AppModel

    /// Sparkle checks GitHub for new versions. Off in debug builds, which
    /// are not signed for release.
    private let updater = SPUStandardUpdaterController(
        startingUpdater: ScrubApp.isReleaseBuild, updaterDelegate: nil, userDriverDelegate: nil)

    private static var isReleaseBuild: Bool {
        #if DEBUG
        false
        #else
        true
        #endif
    }

    init() {
        let preferences = Preferences()
        _preferences = StateObject(wrappedValue: preferences)
        _model = StateObject(wrappedValue: AppModel(preferences: preferences))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .environmentObject(preferences)
                .frame(minWidth: 940, minHeight: 620)
                .preferredColorScheme(.dark)
                .onAppear { NSApp.appearance = NSAppearance(named: .darkAqua) }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshAccess()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 760)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updater.checkForUpdates(nil) }
                    .disabled(!ScrubApp.isReleaseBuild)
            }
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            SettingsView()
                .environmentObject(preferences)
                .preferredColorScheme(.dark)
        }
    }
}
