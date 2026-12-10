import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var dockManager: DockManager

    private let themeColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var hideStandardDockBinding: Binding<Bool> {
        Binding(
            get: { dockManager.hideStandardDock },
            set: { newValue in
                dockManager.setHideStandardDock(newValue)
            }
        )
    }

    private var shrinkStandardDockBinding: Binding<Bool> {
        Binding(
            get: { dockManager.shrinkStandardDock },
            set: { newValue in
                dockManager.setShrinkStandardDock(newValue)
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { dockManager.launchAtLogin },
            set: { newValue in
                dockManager.setLaunchAtLogin(newValue)
            }
        )
    }

    private var iconSizeBinding: Binding<Double> {
        Binding(
            get: { Double(dockManager.iconSize) },
            set: { newValue in
                dockManager.iconSize = CGFloat(newValue)
            }
        )
    }

    private var formattedAutoHideDelay: String {
        String(format: "%.1f s", dockManager.autoHideDelay).replacingOccurrences(of: ".", with: ",")
    }

    var body: some View {
        TabView {
            designTab
                .tabItem {
                    Label("Design", systemImage: "paintbrush")
                }

            behaviorAndSystemTab
                .tabItem {
                    Label("Verhalten & System", systemImage: "gearshape")
                }

            appsTab
                .tabItem {
                    Label("Apps", systemImage: "square.grid.2x2")
                }
        }
        .frame(width: 560, height: 500)
        .onAppear {
            dockManager.refreshLaunchAtLoginStatus()
        }
    }

    // MARK: - Tab 1: Design & Themes

    private var designTab: some View {
        Form {
            Section {
                LazyVGrid(columns: themeColumns, spacing: 10) {
                    ForEach(DockTheme.allCases) { theme in
                        ThemePreviewCard(
                            theme: theme,
                            isSelected: dockManager.theme == theme
                        ) {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                dockManager.theme = theme
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Dock-Theme")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Icon-Größe")
                        Spacer()
                        Text("\(Int(dockManager.iconSize.rounded())) px")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if Int(dockManager.iconSize.rounded()) != Int(DockManager.defaultIconSize) {
                            Button("Standard") {
                                dockManager.iconSize = DockManager.defaultIconSize
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "app.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        Slider(
                            value: iconSizeBinding,
                            in: Double(DockManager.minIconSize)...Double(DockManager.maxIconSize),
                            step: 2
                        )

                        Image(systemName: "app.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("Aktivitäts-Anzeige", selection: $dockManager.indicatorStyle) {
                    ForEach(DockIndicatorStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Hover-Vergrößerung", selection: $dockManager.magnificationStyle) {
                    ForEach(DockMagnificationStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Feinabstimmung")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 2: Behavior & System Dock

    private var behaviorAndSystemTab: some View {
        Form {
            Section {
                Toggle("CleanDock automatisch ausblenden", isOn: $dockManager.autoHideCleanDock)

                if dockManager.autoHideCleanDock {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Ausblenden nach")
                            Spacer()
                            Text(formattedAutoHideDelay)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        Slider(
                            value: $dockManager.autoHideDelay,
                            in: DockManager.minAutoHideDelay...DockManager.maxAutoHideDelay,
                            step: 0.5
                        )
                    }
                    .padding(.top, 2)
                }

                Text("Gleitet nach der eingestellten Zeit nach unten weg und öffnet sich sofort wieder am unteren Bildschirmrand (auch beim Ziehen von Dateien).")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Direkt nach dem Hochfahren starten (Autostart)", isOn: launchAtLoginBinding)

                if dockManager.launchAtLoginRequiresApproval {
                    HStack {
                        Label("Freigabe in macOS-Anmeldeobjekten erforderlich.", systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Anmeldeobjekte öffnen…") {
                            LoginItemController.openLoginItemsSettings()
                        }
                        .font(.caption)
                    }
                }
            } header: {
                Text("CleanDock-Verhalten")
            }

            Section {
                Toggle("Standard-macOS-Dock automatisch verstecken", isOn: hideStandardDockBinding)
                    .disabled(dockManager.isApplyingSystemDockChange)

                Toggle("Standard-Dock zusätzlich extrem verkleinern (Minimum)", isOn: shrinkStandardDockBinding)
                    .disabled(dockManager.isApplyingSystemDockChange)

                Text("Versteckt das Apple-Dock (autohide + 1000 s) bzw. verkleinert es auf Minimum (tilesize = 1). Deine bisherige Größe wird gesichert.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(
                    "Beim Beenden von CleanDock Standard-Dock wiederherstellen",
                    isOn: $dockManager.restoreStandardDockOnQuit
                )

                HStack {
                    Button {
                        dockManager.restoreStandardDockNow()
                    } label: {
                        Label("Standard-Dock sofort wiederherstellen", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(dockManager.isApplyingSystemDockChange)

                    Spacer()

                    Button("Aktive Ecken…") {
                        openDesktopAndDockSettings()
                    }
                    .help("Öffnet Systemeinstellungen → Schreibtisch & Dock")

                    if dockManager.isApplyingSystemDockChange {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .padding(.top, 4)

                if let status = dockManager.statusMessage {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = dockManager.lastErrorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Standard-macOS-Dock")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 3: Pinned Apps

    private var appsTab: some View {
        Form {
            Section {
                if dockManager.pinnedItems.isEmpty {
                    Text("Noch keine Apps angepinnt. Ziehe beliebige .app-Dateien direkt auf das CleanDock oder klicke auf „App hinzufügen“.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(dockManager.pinnedItems) { item in
                        HStack(spacing: 10) {
                            Image(nsImage: item.icon)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 24, height: 24)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.body)
                                Text(item.bundleURL.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Button(role: .destructive) {
                                dockManager.unpinApp(item)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .help("Aus dem Dock entfernen")
                        }
                    }
                }

                HStack {
                    Button {
                        dockManager.presentAddAppPanel()
                    } label: {
                        Label("App hinzufügen…", systemImage: "plus")
                    }

                    Spacer()

                    Text("Finder & Papierkorb werden nie angezeigt.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Angepinnte Apps")
            } footer: {
                Text("Tipp: Icons lassen sich direkt im Dock per Drag & Drop umsortieren. Für die App-Übersicht kannst du /System/Applications/Apps.app hinzufügen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func openDesktopAndDockSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Theme Preview Card

private struct ThemePreviewCard: View {
    let theme: DockTheme
    let isSelected: Bool
    let onSelect: () -> Void

    private var previewShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.isCapsule ? 999 : 8, style: .continuous)
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 6) {
                // Mini desktop wallpaper + mini dock bar preview
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.24, green: 0.36, blue: 0.56).opacity(0.65),
                                    Color(red: 0.16, green: 0.20, blue: 0.34).opacity(0.85)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(height: 52)

                    // Mini dock pill inside the wallpaper preview
                    VStack(spacing: 2) {
                        HStack(spacing: 5) {
                            miniTile(color: Color(red: 0.26, green: 0.66, blue: 0.99), running: true)
                            miniTile(color: Color(red: 0.32, green: 0.82, blue: 0.56), running: false)
                            miniTile(color: Color(red: 0.99, green: 0.62, blue: 0.25), running: true)
                        }
                        .padding(.horizontal, theme.isCapsule ? 10 : 7)
                        .padding(.vertical, 5)
                        .background(
                            previewShape
                                .fill(
                                    LinearGradient(
                                        colors: theme.previewFillColors,
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        )
                        .overlay(
                            previewShape
                                .strokeBorder(theme.borderGradient, lineWidth: max(0.8, theme.borderLineWidth))
                        )
                        .shadow(color: theme.shadowColor, radius: 4, y: 2)
                    }
                    .padding(.bottom, 6)
                }

                VStack(spacing: 1) {
                    Text(theme.displayName)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(theme.subtitle)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.10),
                        lineWidth: isSelected ? 2 : 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func miniTile(color: Color, running: Bool) -> some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(color)
                .frame(width: 13, height: 13)
            Circle()
                .fill(theme.indicatorColor(isActive: running))
                .frame(width: 2.5, height: 2.5)
                .opacity(running ? 1 : 0)
        }
    }
}
