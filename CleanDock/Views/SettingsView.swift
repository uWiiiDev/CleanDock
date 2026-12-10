import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var dockManager: DockManager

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
        Form {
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

                Text("Icons lassen sich direkt im CleanDock per Drag & Drop umsortieren. Ziehe eine laufende App in den angepinnten Bereich, um sie direkt dort anzuheften.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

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

                Text("Wenn aktiv, gleitet CleanDock nach der gewählten Zeit nach unten weg und öffnet sich sofort wieder, sobald die Maus den unteren Bildschirmrand berührt.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Toggle("Direkt nach dem Hochfahren starten (Autostart)", isOn: launchAtLoginBinding)

                if dockManager.launchAtLoginRequiresApproval {
                    HStack {
                        Label(
                            "Freigabe in macOS-Anmeldeobjekten erforderlich.",
                            systemImage: "info.circle"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)

                        Spacer()

                        Button("Anmeldeobjekte öffnen…") {
                            LoginItemController.openLoginItemsSettings()
                        }
                        .font(.caption)
                    }
                } else {
                    Text("Startet CleanDock automatisch bei der Anmeldung am Mac. Am besten vorher in den Ordner „Programme“ ziehen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Darstellung & Verhalten")
            }

            Section {
                Toggle("Standard-macOS-Dock automatisch verstecken", isOn: hideStandardDockBinding)
                    .disabled(dockManager.isApplyingSystemDockChange)

                Toggle("Standard-Dock zusätzlich extrem verkleinern (Minimum)", isOn: shrinkStandardDockBinding)
                    .disabled(dockManager.isApplyingSystemDockChange)

                Text(
                    "Setzt tilesize auf 1 und deaktiviert Vergrößerung, damit das Apple-Dock selbst in Mission Control kaum sichtbar ist. Deine bisherige Dock-Größe wird gesichert und beim Wiederherstellen zurückgesetzt."
                )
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

            Section {
                if dockManager.pinnedItems.isEmpty {
                    Text("Noch keine Apps angepinnt. Ziehe beliebige .app-Dateien direkt auf das CleanDock oder klicke auf „App hinzufügen“.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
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
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 700)
        .onAppear {
            dockManager.refreshLaunchAtLoginStatus()
        }
    }

    private func openDesktopAndDockSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
