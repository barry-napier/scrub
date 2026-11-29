import AppKit
import SwiftUI

/// The ignore list: places Scrub never shows or removes (S7, F9.1).
struct SettingsView: View {
    @EnvironmentObject private var preferences: Preferences
    @State private var chosen: String?

    var body: some View {
        Form {
            Section {
                List(preferences.ignoredPaths, id: \.self, selection: $chosen) { path in
                    Text(path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                }
                .frame(minHeight: 160)
                HStack {
                    Button("Add…") { add() }
                    Button("Remove") {
                        preferences.ignoredPaths.removeAll { $0 == chosen }
                        chosen = nil
                    }
                    .disabled(chosen == nil)
                }
            } header: {
                Text("Never touch these")
            } footer: {
                Text("Scrub never shows or removes these files and folders, or anything in them.")
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(ThemeBackground())
        .tint(Theme.pink)
        .frame(width: 480, height: 340)
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Ignore"
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach(preferences.ignore)
    }
}
