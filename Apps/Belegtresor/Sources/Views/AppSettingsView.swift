import SwiftUI
import SwiftData
import StudioKit
import UserNotifications
import UIKit
import UniformTypeIdentifiers

/// StudioKit-`SettingsView` + app-spezifische Sektionen: Erinnerungs-Status,
/// CSV-Archiv-Export (Pro) und Voll-Backup mit Fotos (bewusst frei — Datensicherheit
/// ist Kernversprechen eines "Tresors", keine Abo-Schicht).
struct AppSettingsView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query private var items: [PurchaseItem]

    @State private var showPaywall = false
    @State private var csvShareItem: FileShareItem?
    @State private var backupShareItem: FileShareItem?
    @State private var showBackupImporter = false
    @State private var restoreResult: VaultBackup.RestoreResult?
    @State private var showRestoreFailed = false
    @State private var isExportingBackup = false

    var body: some View {
        NavigationStack {
            SettingsView {
                Section("settings.section.belegtresor") {
                    reminderRow
                    Button {
                        exportTapped()
                    } label: {
                        Label("settings.export", systemImage: "square.and.arrow.up")
                    }
                }
                backupSection
                ShowcaseSettingsRows()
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
        .task { await refreshReminderStatus() }
    }

    @State private var remindersEnabled: Bool?

    @ViewBuilder
    private var reminderRow: some View {
        if remindersEnabled == false {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Label("settings.reminders.off", systemImage: "bell.slash")
            }
        } else {
            Label("settings.reminders.on", systemImage: "bell.badge")
        }
    }

    // MARK: - Backup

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
            Button {
                showBackupImporter = true
            } label: {
                Label("settings.backup.import", systemImage: "arrow.up.doc")
            }
        } header: {
            Text("settings.section.backup")
        } footer: {
            Text("settings.backup.footer")
        }
    }

    /// Fotos werden Base64-kodiert — bei großen Tresoren dauert das; deshalb abseits
    /// des Main-Threads bauen und solange den Button sperren.
    private func exportBackup() {
        isExportingBackup = true
        let document = VaultBackup.document(items: Array(items))
        Task.detached(priority: .userInitiated) {
            let url: URL? = {
                guard let data = try? VaultBackup.encode(document) else { return nil }
                let target = FileManager.default.temporaryDirectory
                    .appendingPathComponent(VaultBackup.fileName())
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
            let document = try VaultBackup.decode(Data(contentsOf: url))
            restoreResult = try VaultBackup.restore(document, into: context)
            // Wiederhergestellte Fristen sollen auch erinnern + im Widget stehen.
            let allItems = (try? context.fetch(FetchDescriptor<PurchaseItem>())) ?? []
            WidgetBridge.update(items: allItems)
            Task { await NotificationScheduler.rescheduleAll(items: allItems) }
            Haptics.success()
        } catch {
            showRestoreFailed = true
        }
    }

    private func exportTapped() {
        ProActionGate(subs).run($showPaywall) {
            exportCSV()
        }
    }

    private func exportCSV() {
        let calendar = Calendar.current
        let csv = CSVExporter.csv(items: Array(items), now: .now, calendar: calendar)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(CSVExporter.fileName(now: .now, calendar: calendar))
        do {
            try csv.data(using: .utf8)?.write(to: url, options: .atomic)
            csvShareItem = FileShareItem(url: url)
        } catch {
            // Temp-Verzeichnis nicht beschreibbar — kein Crash, Export entfällt still.
        }
    }

    @MainActor
    private func refreshReminderStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        remindersEnabled = settings.authorizationStatus != .denied
    }
}
