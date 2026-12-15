import SwiftUI
import SwiftData
import StudioKit
import UserNotifications
import UIKit

/// Detail-Screen: Foto-Galerie, Status-Karte, Kaufdaten, Erinnerungs-Zeile und
/// Reklamations-PDF (Pro).
struct PurchaseDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config

    let item: PurchaseItem

    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var showPaywall = false
    @State private var isRenderingPDF = false
    @State private var pdfShareItem: FileShareItem?
    @State private var notificationsDenied = false

    private let calendar = Calendar.current

    var body: some View {
        ScrollView {
            VStack(spacing: StudioSpacing.lg) {
                PhotoGalleryView(item: item) { showEdit = true }
                statusCard
                purchaseCard
                reminderRow
                pdfButton
            }
            .padding(StudioSpacing.lg)
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEdit = true } label: { Image(systemName: "pencil") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("common.delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) { AddPurchaseView(item: item) }
        .sheet(item: $pdfShareItem) { share in
            ShareSheet(items: [share.url])
        }
        .paywall(isPresented: $showPaywall)
        .confirmationDialog("delete.confirm.title",
                            isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("common.delete", role: .destructive) {
                VaultActions.delete(item: item, context: context)
                dismiss()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("delete.confirm.message")
        }
        .overlay {
            if isRenderingPDF {
                ZStack {
                    Color.black.opacity(0.2).ignoresSafeArea()
                    ProgressView()
                        .padding(StudioSpacing.lg)
                        .background(.regularMaterial,
                                    in: RoundedRectangle(cornerRadius: StudioRadius.md))
                }
            }
        }
        .task { await refreshNotificationStatus() }
        // Erfolgs-Haptik, sobald das Reklamations-PDF fertig gerendert ist (nicht beim Schließen).
        .sensoryFeedback(.success, trigger: pdfShareItem?.id) { _, new in new != nil }
    }

    // MARK: - Karten

    private var statusCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                ExpiryBadge(item: item, prominent: true)
                if status == .receiptOnly {
                    // Beleg ohne Garantiefrist (Steuerbeleg, Barquittung): kein Countdown,
                    // kein „abgelaufen" — der Eintrag ist einfach ein verwahrter Beleg.
                    Text("detail.receiptOnly.hint")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("detail.warrantyUntil \(end.formatted(date: .long, time: .omitted))")
                        .font(.studioHeadline)
                    // Garantie-Dial: Restlaufzeit als Kombinationsschloss-Ring.
                    WarrantyDialView(daysRemaining: days,
                                     remainingFraction: 1 - elapsedFraction,
                                     status: status)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, StudioSpacing.xs)
                    if status == .expired {
                        Text("detail.expired.hint")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var purchaseCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                LabeledContent("detail.retailer",
                               value: item.retailer.isEmpty ? "–" : item.retailer)
                LabeledContent("detail.purchaseDate",
                               value: item.purchaseDate.formatted(date: .long, time: .omitted))
                LabeledContent("detail.price", value: formattedCurrency(item.price))
                LabeledContent("detail.category") {
                    Label(LocalizedStringKey(item.category.titleKey),
                          systemImage: item.category.symbol)
                }
                if !item.serialNumber.isEmpty {
                    LabeledContent("detail.serialNumber", value: item.serialNumber)
                }
                LabeledContent("detail.warranty") {
                    if status == .receiptOnly {
                        Text("detail.warranty.none")
                    } else if item.extraWarrantyMonths > 0 {
                        Text("detail.warranty.monthsPlus \(item.warrantyMonths) \(item.extraWarrantyMonths)")
                    } else {
                        Text("add.months \(item.warrantyMonths)")
                    }
                }
                if !item.note.isEmpty {
                    VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                        Text("detail.note")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                        Text(item.note)
                            .font(.studioBody)
                    }
                }
            }
            .font(.studioBody)
        }
    }

    /// Ehrliche Erinnerungs-Zeile: „aktiv" steht hier nur, wenn der Planner den Eintrag
    /// wirklich einplant — abgelaufene und Nur-Beleg-Einträge bekommen einen neutralen Text.
    private var reminderRow: some View {
        let state = WarrantyMath.reminderDisplayState(status: status,
                                                      notificationsDenied: notificationsDenied)
        return StudioCard {
            HStack(spacing: StudioSpacing.sm) {
                Image(systemName: state == .active ? "bell.badge" : "bell.slash")
                    .foregroundStyle(state == .active ? config.accent : Color.secondary)
                Group {
                    switch state {
                    case .active:
                        Text("detail.reminders.on")
                    case .denied:
                        Text("detail.reminders.off").foregroundStyle(.secondary)
                    case .expired:
                        Text("detail.reminders.expired").foregroundStyle(.secondary)
                    case .receiptOnly:
                        Text("detail.reminders.receiptOnly").foregroundStyle(.secondary)
                    }
                }
                .font(.studioCaption)
            }
        }
        .accessibilityIdentifier("detail.reminders")
    }

    private var pdfButton: some View {
        Button {
            pdfTapped()
        } label: {
            Label("detail.pdf", systemImage: "doc.richtext")
        }
        .buttonStyle(.studio)
        .accessibilityIdentifier("detail.pdf")
        .disabled(isRenderingPDF)
    }

    // MARK: - Status-Helfer

    private var end: Date { item.warrantyEnd(calendar: calendar) }
    private var days: Int { item.daysRemaining(now: .now, calendar: calendar) }
    private var status: WarrantyStatus { item.warrantyStatus(now: .now, calendar: calendar) }

    /// Verstrichener Anteil der Garantiezeit (0...1) für den Fortschrittsbalken.
    private var elapsedFraction: Double {
        let total = end.timeIntervalSince(item.purchaseDate)
        guard total > 0 else { return 1 }
        let elapsed = Date.now.timeIntervalSince(item.purchaseDate)
        return min(max(elapsed / total, 0), 1)
    }

    @MainActor
    private func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsDenied = settings.authorizationStatus == .denied
    }

    // MARK: - Reklamations-PDF (Pro, via ProActionGate)

    private func pdfTapped() {
        ProActionGate(subs).run($showPaywall) {
            Task { await renderPDF() }
        }
    }

    @MainActor
    private func renderPDF() async {
        isRenderingPDF = true
        defer { isRenderingPDF = false }

        let input = makePDFInput()
        // Rendering auf einem Hintergrund-Task (Fotos dekodieren kann dauern);
        // `ClaimPDFInput` ist vollständig Sendable.
        let data = await Task.detached(priority: .userInitiated) {
            ClaimPDFRenderer.render(input)
        }.value

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(input.fileName)
        do {
            try data.write(to: url, options: .atomic)
            pdfShareItem = FileShareItem(url: url)
            // Glücksmoment: Reklamations-PDF fertig → Review-Prompt-Zähler (StudioKit).
            ReviewMoment.celebrate()
        } catch {
            // Temp-Verzeichnis nicht beschreibbar — extrem unwahrscheinlich; kein Crash.
        }
    }

    private func makePDFInput() -> ClaimPDFInput {
        var rows: [ClaimPDFInput.Row] = [
            .init(label: String(localized: "pdf.product"), value: item.name),
            .init(label: String(localized: "pdf.retailer"),
                  value: item.retailer.isEmpty ? "–" : item.retailer),
            .init(label: String(localized: "pdf.purchaseDate"),
                  value: item.purchaseDate.formatted(date: .long, time: .omitted)),
            .init(label: String(localized: "pdf.price"), value: formattedCurrency(item.price)),
            .init(label: String(localized: "pdf.category"), value: item.category.localizedTitle)
        ]

        if !item.serialNumber.isEmpty {
            rows.append(.init(label: String(localized: "pdf.serialNumber"),
                              value: item.serialNumber))
        }

        if status == .receiptOnly {
            // Reiner Beleg: keine Frist-Zeilen, ehrlicher Status statt „abgelaufen".
            rows.append(.init(label: String(localized: "pdf.warrantyDuration"),
                              value: String(localized: "pdf.warranty.none")))
            rows.append(.init(label: String(localized: "pdf.status"),
                              value: String(localized: "pdf.status.receiptOnly")))
        } else {
            var warrantyValue = String(format: NSLocalizedString("pdf.warranty.months", comment: ""),
                                       item.warrantyMonths)
            if item.extraWarrantyMonths > 0 {
                warrantyValue += " " + String(format: NSLocalizedString("pdf.warranty.extra", comment: ""),
                                              item.extraWarrantyMonths)
            }
            rows.append(.init(label: String(localized: "pdf.warrantyDuration"), value: warrantyValue))
            rows.append(.init(label: String(localized: "pdf.warrantyUntil"),
                              value: end.formatted(date: .long, time: .omitted),
                              emphasized: true))

            let statusValue: String
            if status == .expired {
                statusValue = String(format: NSLocalizedString("pdf.status.expired", comment: ""),
                                     end.formatted(date: .long, time: .omitted))
            } else {
                statusValue = String(format: NSLocalizedString("pdf.status.active", comment: ""),
                                     max(days, 0))
            }
            rows.append(.init(label: String(localized: "pdf.status"), value: statusValue))
        }

        // Fotos als Data laden; fehlende Dateien werden im PDF als Zeile vermerkt.
        var photoJPEGs: [Data] = []
        var missingCount = 0
        for photo in item.photos.sorted(by: { $0.createdAt < $1.createdAt }) {
            if let data = ReceiptImageStore.loadData(itemID: item.id, fileName: photo.fileName) {
                photoJPEGs.append(data)
            } else {
                missingCount += 1
            }
        }

        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "yyyyMMdd"
        let fileName = "\(String(localized: "pdf.filename.prefix"))-"
            + "\(ClaimPDFRenderer.slugified(item.name))-"
            + "\(dayFormatter.string(from: .now)).pdf"

        return ClaimPDFInput(
            title: String(localized: "pdf.title"),
            subtitle: String(localized: "pdf.subtitle"),
            createdText: Date.now.formatted(date: .abbreviated, time: .omitted),
            rows: rows,
            noteLabel: item.note.isEmpty ? nil : String(localized: "pdf.note"),
            noteText: item.note.isEmpty ? nil : item.note,
            receiptsHeading: String(localized: "pdf.receipts"),
            photoMissingText: String(localized: "pdf.photoMissing"),
            missingPhotoCount: missingCount,
            photoJPEGs: photoJPEGs,
            footerText: String(localized: "pdf.footer"),
            disclaimerText: String(localized: "pdf.disclaimer"),
            accent: .init(red: 0.15, green: 0.38, blue: 0.72),
            fileName: fileName
        )
    }
}

// MARK: - ShareSheet-Helfer (auch vom CSV-Export in den Einstellungen genutzt)

struct FileShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
