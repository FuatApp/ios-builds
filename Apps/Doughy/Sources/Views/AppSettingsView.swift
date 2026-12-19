import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UserNotifications
import UIKit
import StudioKit

/// Tab 4 — StudioKit-`SettingsView` mit Sektionen: Erinnerungen (an/aus + Ruhezeit),
/// Voll-Backup (FREE — Vertrauens-Feature der No-Cloud-App) und Starter-Verwaltung (Archiv).
struct AppSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Starter.createdAt) private var allStarters: [Starter]
    @Query private var bakes: [Bake]

    @AppStorage("doughy.reminders.enabled") private var remindersEnabled = true
    @AppStorage("doughy.selectedStarterID") private var selectedIDString = ""

    @State private var includePhotosInBackup = true
    @State private var backupShareItem: FileShareItem?
    @State private var showBackupImporter = false
    @State private var restoreResult: DoughyBackup.RestoreResult?
    @State private var showRestoreFailed = false
    @State private var isExportingBackup = false
    @State private var notificationsDenied = false
    @State private var starterPendingDeletion: Starter?
    @State private var showPaywall = false
    @Environment(SubscriptionManager.self) private var subs
    @Environment(CrumbController.self) private var crumb

    var body: some View {
        NavigationStack {
            SettingsView {
                remindersSection
                if crumb.offersSettings {
                    crumbSection
                }
                backupSection
                startersSection
            }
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
        .alert("settings.starters.delete.title", isPresented: Binding(
            get: { starterPendingDeletion != nil },
            set: { if !$0 { starterPendingDeletion = nil } }
        )) {
            Button("common.delete", role: .destructive) {
                if let starter = starterPendingDeletion { deleteStarter(starter) }
                starterPendingDeletion = nil
            }
            Button("common.cancel", role: .cancel) { starterPendingDeletion = nil }
        } message: {
            if let starter = starterPendingDeletion {
                Text("settings.starters.delete.message \(starter.name)")
            }
        }
        .paywall(isPresented: $showPaywall)
        .task { await refreshNotificationStatus() }
    }

    // MARK: - Erinnerungen

    private var remindersSection: some View {
        Section {
            Toggle("settings.reminders.toggle", isOn: $remindersEnabled)
                .accessibilityIdentifier("settings.reminders.toggle")
                .onChange(of: remindersEnabled) {
                    Task { await applyReminderChange() }
                }
            if notificationsDenied, remindersEnabled {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("settings.reminders.denied", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("settings.section.reminders")
        } footer: {
            Text("settings.reminders.footer")
        }
    }

    private func applyReminderChange() async {
        if remindersEnabled {
            _ = await NotificationManager.requestAuthorization()
        }
        await refreshNotificationStatus()
        let payload = allStarters.filter { !$0.isArchived }.map {
            (id: $0.id, name: $0.name, lastFedAt: $0.lastFedAt,
             intervalHours: $0.feedIntervalHours)
        }
        await FeedReminderScheduler.rescheduleAll(starters: payload, enabled: remindersEnabled)
    }

    private func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsDenied = settings.authorizationStatus == .denied
    }

    // MARK: - Werbung (nur Gratisversion)

    private var crumbSection: some View {
        Section {
            // Kann passende Werbung nur abschalten; ohne „Erlauben" in iOS bleibt sie allgemein.
            Toggle("settings.crumb.personal", isOn: Binding(
                get: { crumb.personalAds },
                set: { on in Task { @MainActor in crumb.setInterestAds(on) } }
            ))
            .disabled(crumb.tracking != .allowed)
            .accessibilityIdentifier("settings.crumb.personal")
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Label("settings.crumb.system", systemImage: "hand.raised")
            }
            .accessibilityIdentifier("settings.crumb.system")
        } header: {
            Text("settings.section.crumb")
        } footer: {
            Text(crumb.tracking == .allowed
                 ? LocalizedStringKey("settings.crumb.footer")
                 : LocalizedStringKey("settings.crumb.footer.locked"))
        }
    }

    // MARK: - Backup (FREE)

    private var backupSection: some View {
        Section {
            Toggle("settings.backup.includePhotos", isOn: $includePhotosInBackup)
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

    /// Fotos werden Base64-kodiert — bei vielen Broten dauert das; deshalb das
    /// Encoding abseits des Main-Threads und solange den Button sperren.
    private func exportBackup() {
        isExportingBackup = true
        let document = DoughyBackup.document(starters: Array(allStarters),
                                             bakes: Array(bakes),
                                             includePhotos: includePhotosInBackup)
        Task.detached(priority: .userInitiated) {
            let url: URL? = {
                guard let data = try? DoughyBackup.encode(document) else { return nil }
                let target = FileManager.default.temporaryDirectory
                    .appendingPathComponent(DoughyBackup.fileName())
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
            let document = try DoughyBackup.decode(Data(contentsOf: url))
            restoreResult = try DoughyBackup.restore(document, into: context)
            Haptics.success()
            WidgetBridge.refresh(context, preferredID: UUID(uuidString: selectedIDString))
        } catch {
            showRestoreFailed = true
        }
    }

    // MARK: - Starter-Verwaltung (Archiv)

    private var startersSection: some View {
        Section {
            if allStarters.isEmpty {
                Text("settings.starters.empty")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            ForEach(allStarters) { starter in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: starter.name)
                        if starter.isArchived {
                            Text("settings.starters.archived")
                                .font(.studioCaption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(starter.isArchived
                           ? "settings.starters.unarchive"
                           : "settings.starters.archive") {
                        toggleArchive(starter)
                    }
                    .font(.studioCaption)
                    .buttonStyle(.bordered)
                }
                .swipeActions(edge: .trailing) {
                    Button("common.delete", role: .destructive) {
                        starterPendingDeletion = starter
                    }
                }
            }
        } header: {
            Text("settings.section.starters")
        } footer: {
            Text("settings.starters.footer")
        }
    }

    private func toggleArchive(_ starter: Starter) {
        // Aufwecken zählt wie Neu-Anlegen gegen das Free-Limit (1 aktiver Starter).
        if starter.isArchived {
            let activeCount = allStarters.filter { !$0.isArchived }.count
            if FreeLimit.blocksNewStarter(activeStarterCount: activeCount), !subs.isPro {
                showPaywall = true
                return
            }
        }
        starter.isArchived.toggle()
        try? context.save()
        Haptics.selection()
        WidgetBridge.refresh(context, preferredID: UUID(uuidString: selectedIDString))
    }

    private func deleteStarter(_ starter: Starter) {
        context.delete(starter)
        try? context.save()
        WidgetBridge.refresh(context, preferredID: UUID(uuidString: selectedIDString))
    }
}
