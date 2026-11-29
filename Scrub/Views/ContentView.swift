import ScrubCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
                .frame(width: 228)
            Rectangle().fill(Theme.edge).frame(width: 1)
            VStack(spacing: 0) {
                if !model.hasFullDiskAccess {
                    AccessBanner()
                        .padding([.horizontal, .top], 20)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                // Switching sections is instant: it happens many times a session.
                switch model.section ?? .smartScan {
                case .smartScan: SmartScanView()
                case .junk: JunkView()
                case .largeFiles: LargeFilesView()
                case .uninstaller: UninstallerView()
                case .history: HistoryView()
                }
            }
            .padding(.top, 12)
            .animation(Motion.spring, value: model.hasFullDiskAccess)
            .overlay(alignment: .bottom) {
                if let toast = model.toast {
                    ToastView(toast: toast) { model.dismissToast(toast) }
                        .id(toast.id)
                        .padding(.bottom, 76)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .foregroundStyle(Theme.text)
        .tint(Theme.pink)
        .background(ThemeBackground())
        #if DEBUG
        .onAppear {
            // Screenshot aid: `-ScrubWindow 940x620`.
            if let size = UserDefaults.standard.string(forKey: "ScrubWindow")?.split(separator: "x").compactMap({ Double($0) }),
               size.count == 2 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    // Placed on the main screen, so screenshots work whichever screen it opened on.
                    if let window = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel) }),
                       let screen = NSScreen.screens.first {
                        let frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: size[0], height: size[1]))
                        window.setFrame(NSRect(x: screen.visibleFrame.minX + 60, y: screen.visibleFrame.maxY - frame.height - 60,
                                               width: frame.width, height: frame.height), display: true)
                    }
                }
            }
        }
        #endif
        .sheet(item: $model.pendingClean) { request in
            CleanPreviewSheet(request: request)
        }
        .sheet(isPresented: Binding(get: { model.lastReport != nil }, set: { if !$0 { model.lastReport = nil } })) {
            if let report = model.lastReport { CleanReportSheet(report: report) }
        }
        .overlay {
            // A clean is a short modal task: dim the window, and the card
            // arrives as a surface, centred like any modal.
            if model.isCleaning {
                ZStack {
                    Color.black.opacity(0.35)
                        .transition(.opacity)
                    VStack(spacing: 14) {
                        ProgressView().controlSize(.large)
                        Text("Cleaning…").font(.headline)
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 28)
                    .background(Theme.surface.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.edgeStrong))
                    .shadow(color: .black.opacity(0.4), radius: 30, y: 12)
                    .transition(.materialize(reduce: reduceMotion))
                }
                .ignoresSafeArea()
            }
        }
    }
}

// MARK: - Sidebar

/// The sidebar: the app's name, then the sections in two groups. The
/// chosen section gets a soft lighter fill. ⌘1 to ⌘5 jump between them.
struct Sidebar: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var preferences: Preferences

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                Text("Scrub").font(.title3.weight(.semibold))
            }
            .padding(.horizontal, 22)
            .padding(.top, 44)
            .padding(.bottom, 22)

            group("Clean", [.smartScan, .junk, .largeFiles])
            Rectangle().fill(Theme.edge).frame(height: 1).padding(.vertical, 14)
            group("Manage", [.uninstaller, .history])

            Spacer()
            diskFooter
        }
        .background(Color.black.opacity(0.18))
    }

    private func group(_ title: String, _ sections: [AppModel.Section]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Eyebrow(title).padding(.horizontal, 22).padding(.bottom, 8)
            ForEach(sections) { section in
                SidebarRow(section: section, badge: badge(for: section))
                    .padding(.horizontal, 12)
            }
        }
    }

    private func badge(for section: AppModel.Section) -> String? {
        switch section {
        case .junk: model.junk.flatMap { $0.isEmpty ? nil : $0.totalSize.formattedSize }
        case .largeFiles:
            model.largeFiles.flatMap { files in
                let shown = files.filter { preferences.largeFileFilter.includes($0) }.count
                return shown == 0 ? nil : shown.formatted()
            }
        default: nil
        }
    }

    /// How full the disk is, always in view.
    @ViewBuilder
    private var diskFooter: some View {
        if let disk = model.disk, disk.total > 0 {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Eyebrow("Disk")
                    Spacer()
                    Text("\(disk.available.formattedSize) free")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                // A meter: the fill is used space, the track is a quiet step of the same colour.
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.track)
                        Capsule().fill(Theme.accent)
                            .frame(width: proxy.size.width * CGFloat(Double(disk.used) / Double(disk.total)))
                    }
                }
                .frame(height: 6)
                Text("\(disk.used.formattedSize) of \(disk.total.formattedSize) used")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Disk: \(disk.used.formattedSize) used, \(disk.available.formattedSize) free")
        }
    }
}

private struct SidebarRow: View {
    @EnvironmentObject private var model: AppModel
    let section: AppModel.Section
    let badge: String?
    @State private var hovering = false

    private var isOn: Bool { (model.section ?? .smartScan) == section }

    var body: some View {
        Button { model.section = section } label: {
            HStack(spacing: 11) {
                Image(systemName: section.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(isOn ? Theme.accentInk : Theme.textSecondary)
                Text(section.title)
                    .foregroundStyle(isOn ? Theme.text : Theme.textSecondary)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(isOn ? Theme.text : Theme.textTertiary)
                }
            }
            .font(.system(size: 13.5, weight: isOn ? .semibold : .regular))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isOn ? Color.white.opacity(0.1) : hovering ? Color.white.opacity(0.04) : .clear))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isOn ? Theme.edge : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .keyboardShortcut(KeyEquivalent(Character("\((AppModel.Section.allCases.firstIndex(of: section) ?? 0) + 1)")), modifiers: .command)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityValue(badge ?? "")
    }
}

// MARK: - Shared pieces

/// Shown while Scrub works without Full Disk Access (reduced mode).
struct AccessBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 14) {
            IconSquare(symbol: "lock.shield", size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("Scrub can only see some folders").font(.headline)
                Text("Without Full Disk Access it cannot read the Bin or some app folders. Everything else still works.")
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button("Open Settings") { SystemAccess.openFullDiskAccessSettings() }
                .buttonStyle(.pressable)
            Button("Check Again") { model.refreshAccess() }
                .buttonStyle(.pressableQuiet)
        }
        .padding(14)
        .background(Theme.warning.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.warning.opacity(0.25)))
    }
}

/// Header shared by every section: a small label, a title, and actions.
struct ModuleHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                Text(subtitle)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            actions
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 18)
    }
}

/// A button that scans, or stops the scan while it runs.
struct ScanButton: View {
    @EnvironmentObject private var model: AppModel
    let section: AppModel.Section
    let hasResults: Bool
    let start: () -> Void

    var body: some View {
        if model.isScanning(section) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Button("Stop") { model.stop(section) }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.pressableQuiet)
            }
        } else {
            Button(hasResults ? "Scan Again" : "Scan", action: start)
                .keyboardShortcut("r", modifiers: .command)
                .buttonStyle(.pressable)
                .help("Scan (⌘R)")
        }
    }
}

/// One file or folder as a row panel. Ticked rows get an accent edge and a
/// faint glow, so what will be removed stands out.
struct ItemRow: View {
    @EnvironmentObject private var model: AppModel
    let item: CleanItem
    var detail: String?
    @State private var hovering = false

    var body: some View {
        let ticked = model.isSelected(item)
        HStack(spacing: 12) {
            Toggle(isOn: model.binding(for: item)) { EmptyView() }
                .labelsHidden()
                .accessibilityLabel(Text("Remove \(item.name)"))
            Image(nsImage: item.icon)
                .resizable()
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Text(detail ?? item.url.deletingLastPathComponent().path.abbreviatingHome)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            if !ticked, let owner = item.ownerBundleID, SystemAccess.isRunning(owner) {
                Pill(text: "App is open", symbol: "app.badge", color: Theme.warning)
                    .help("Scrub never removes the files of an open app. Quit it to clean these.")
            }
            Text(item.size.formattedSize)
                .monospacedDigit()
                .foregroundStyle(ticked ? Theme.text : Theme.textSecondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        // Ticked rows carry a faint warm wash and edge. The bright accent
        // edge and glow are for the one row under the pointer, so it never
        // turns into a wall of glowing rows.
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ticked ? Theme.pink.opacity(hovering ? 0.09 : 0.05) : hovering ? Theme.panelRaised : Theme.panel))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    hovering ? AnyShapeStyle(Theme.accent) : ticked ? AnyShapeStyle(Theme.pink.opacity(0.28)) : AnyShapeStyle(Theme.edge),
                    lineWidth: hovering ? 1.2 : 1)
        }
        .shadow(color: hovering ? Theme.pink.opacity(0.22) : .clear, radius: 14)
        .contentShape(Rectangle())
        .onTapGesture { model.binding(for: item).wrappedValue.toggle() }
        .onHover { hovering = $0 }
        .animation(Motion.easeOut(0.15), value: ticked)
        .animation(Motion.easeOut(0.12), value: hovering)
        .contextMenu {
            Button(ticked ? "Untick" : "Tick") { model.binding(for: item).wrappedValue.toggle() }
            Button("Show in Finder") { SystemAccess.reveal(item.url) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The bar at the bottom of a list: how much is ticked, and the clean button.
struct CleanBar: View {
    let items: [CleanItem]
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Eyebrow("Ticked")
                Text("\(items.count.counted("item")) · \(items.totalSize.formattedSize)")
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .rollingNumbers()
                    .animation(Motion.easeOut(0.2), value: items.totalSize)
            }
            Spacer(minLength: 8)
            Button(buttonTitle, action: action)
                .buttonStyle(.pressable)
                .controlSize(.large)
                .fixedSize()
                .disabled(items.isEmpty)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Theme.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.edgeStrong))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
        .padding([.horizontal, .bottom], 16)
    }
}

extension String {
    /// "/Users/sam/Downloads" becomes "~/Downloads".
    var abbreviatingHome: String { (self as NSString).abbreviatingWithTildeInPath }
}

extension CleanItem {
    /// The Finder icon, or for an item that is not on disk, a folder or a
    /// document icon by its name.
    var icon: NSImage {
        if FileManager.default.fileExists(atPath: url.path) { return NSWorkspace.shared.icon(forFile: url.path) }
        // A name like "com.example.app" is a folder, not a ".app" file.
        guard let type = UTType(filenameExtension: url.pathExtension), !type.isDynamic,
              url.pathExtension != "savedState" else { return NSWorkspace.shared.icon(for: .folder) }
        return NSWorkspace.shared.icon(for: type)
    }
}

extension InstalledApp {
    /// The app's own icon, or the generic app icon when it is not on disk.
    var icon: NSImage {
        FileManager.default.fileExists(atPath: url.path)
            ? NSWorkspace.shared.icon(forFile: url.path)
            : NSWorkspace.shared.icon(for: .applicationBundle)
    }
}
