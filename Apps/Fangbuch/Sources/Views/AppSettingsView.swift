import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import StudioKit

/// Tab 5 — StudioKit-`SettingsView` mit Sektionen „Angler & Verein" (§6.7),
/// Voll-Backup (B5, bewusst FREE — Vertrauens-Feature der No-Cloud-App) und
/// CSV-Export der Fangliste (B5, Pro).
struct AppSettingsView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(JettyBoardKeeper.self) private var jetty
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query private var catches: [Catch]
    @Query private var waters: [Water]
    @Query private var trips: [Trip]

    @AppStorage("fangbuch.anglerName") private var anglerName = ""
    @AppStorage("fangbuch.clubName") private var clubName = ""
    @AppStorage("fangbuch.memberNumber") private var memberNumber = ""

    @State private var showPaywall = false
    @State private var csvShareItem: FileShareItem?
    @State private var backupShareItem: FileShareItem?
    @State private var showBackupImporter = false
    @State private var restoreResult: FangbuchBackup.RestoreResult?
    @State private var showRestoreFailed = false
    @State private var isExportingBackup = false

    var body: some View {
        NavigationStack {
            SettingsView {
                Section {
                    TextField("settings.angler.name", text: $anglerName)
                        .accessibilityIdentifier("settings.angler.name")
                    TextField("settings.angler.club", text: $clubName)
                        .accessibilityIdentifier("settings.angler.club")
                    TextField("settings.angler.member", text: $memberNumber)
                        .accessibilityIdentifier("settings.angler.member")
                } header: {
                    Text("settings.section.angler")
                } footer: {
                    Text("settings.angler.footer")
                }

                backupSection

                // Nur Gratisversion mit Werbeplatz: zeigt die iOS-Entscheidung (ATT) und führt zum
                // Ändern in die iOS-Einstellungen. Fangbuch hat keinen eigenen Schalter dafür.
                if jetty.offersAdSettings {
                    Section {
                        LabeledContent("jetty.settings.tracking") {
                            Text(trackingLabel)
                        }
                        .accessibilityIdentifier("jetty.settings.tracking")
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        } label: {
                            Label("jetty.settings.open", systemImage: "gear")
                        }
                        .accessibilityIdentifier("jetty.settings.open")
                    } header: {
                        Text("jetty.settings.section")
                    } footer: {
                        Text("jetty.settings.footer")
                    }
                }

                Section {
                    Button {
                        csvTapped()
                    } label: {
                        if subs.isPro {
                            Label("settings.csv.export", systemImage: "tablecells")
                        } else {
                            Label("settings.csv.pro", systemImage: "lock.fill")
                        }
                    }
                    .accessibilityIdentifier("settings.csv.export")
                } header: {
                    Text("settings.section.csv")
                } footer: {
                    Text("settings.csv.footer")
                }

                Section {
                    // §6.7: keine Rechtsauskunft — maßgeblich ist die Gewässerordnung.
                    Text("settings.notice")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("settings.section.notice")
                }
            }
        }
        .paywall(isPresented: $showPaywall)
        .sheet(item: $csvShareItem) { share in
            ShareSheet(items: [share.url])
        }
        .sheet(item: $backupShareItem) { share in
            ShareSheet(items: [share.url])
        }
        .fileImporter(isPresented: $showBackupImporter,
                      allowedContentTypes: [.json]) { result in
            importBackup(result)
        }
        .alert("backup.result.title", isPresented: Binding(
            get: { restoreResult != nil },
            set: { if !$0 { restoreResult = nil } }
        )) {
            Button("common.ok", role: .cancel) { restoreResult = nil }
        } message: {
            if let restoreResult {
                Text("backup.result.message \(restoreResult.imported) \(restoreResult.skipped)")
            }
        }
        .alert("backup.failed.title", isPresented: $showRestoreFailed) {
            Button("common.ok", role: .cancel) {}
        } message: {
            Text("backup.failed.message")
        }
    }

    private var trackingLabel: LocalizedStringKey {
        switch jetty.tracking {
        case .allowed: "jetty.settings.tracking.allowed"
        case .declined: "jetty.settings.tracking.declined"
        case .open: "jetty.settings.tracking.open"
        }
    }

    // MARK: - Backup (B5, Free)

    private var backupSection: some View {
        Section {
            Button {
                exportBackup()
            } label: {
                if isExportingBackup {
                    HStack {
                        Label("settings.backup.export", systemImage: "arrow.down.doc")
                        Spacer()
                        ProgressView()
                    }
                } else {
                    Label("settings.backup.export", systemImage: "arrow.down.doc")
                }
            }
            .disabled(isExportingBackup)
            .accessibilityIdentifier("settings.backup.export")
            Button {
                showBackupImporter = true
            } label: {
                Label("settings.backup.import", systemImage: "arrow.up.doc")
            }
            .accessibilityIdentifier("settings.backup.import")
        } header: {
            Text("settings.section.backup")
        } footer: {
            Text("settings.backup.footer")
        }
    }

    /// Fotos werden Base64-kodiert — bei großen Fangbüchern dauert das; deshalb das
    /// Encoding abseits des Main-Threads und solange den Button sperren.
    private func exportBackup() {
        isExportingBackup = true
        let document = FangbuchBackup.document(waters: Array(waters),
                                               trips: Array(trips),
                                               catches: Array(catches))
        Task.detached(priority: .userInitiated) {
            let url: URL? = {
                guard let data = try? FangbuchBackup.encode(document) else { return nil }
                let target = FileManager.default.temporaryDirectory
                    .appendingPathComponent(FangbuchBackup.fileName())
                return (try? data.write(to: target, options: .atomic)) != nil ? target : nil
            }()
            await MainActor.run {
                isExportingBackup = false
                if let url {
                    backupShareItem = FileShareItem(url: url)
                }
            }
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        guard let url = try? result.get() else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let document = try FangbuchBackup.decode(Data(contentsOf: url))
            restoreResult = try FangbuchBackup.restore(document, into: context)
            Haptics.success()
        } catch {
            showRestoreFailed = true
        }
    }

    // MARK: - CSV (B5, Pro)

    private func csvTapped() {
        ProActionGate(subs).run($showPaywall) {
            exportCSV()
        }
    }

    private func exportCSV() {
        let calendar = Calendar.current
        let csv = CatchCSV.csv(catches: catches.map(\.statsInput), calendar: calendar)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(CatchCSV.fileName(calendar: calendar))
        do {
            try csv.data(using: .utf8)?.write(to: url, options: .atomic)
            csvShareItem = FileShareItem(url: url)
        } catch {
            // Temp-Verzeichnis nicht beschreibbar — kein Crash, Export entfällt still.
        }
    }
}
