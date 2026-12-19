import SwiftUI
import SwiftData
import StudioKit
import PhotosUI
import AVFoundation
import UIKit
import UniformTypeIdentifiers

/// Add-/Edit-Formular (ein View, zwei Modi über `item`). Neue Fotos werden bis zum Sichern
/// zwischengespeichert und erst dann via `ReceiptImageStore` persistiert — so entsteht nie
/// ein `ReceiptPhoto`-Datensatz ohne Datei.
struct AddPurchaseView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.openURL) private var openURL

    let item: PurchaseItem?

    @State private var name: String
    @State private var retailer: String
    @State private var purchaseDate: Date
    @State private var priceText: String
    @State private var category: PurchaseCategory
    @State private var warrantyMonths: Int
    @State private var extraWarrantyMonths: Int
    @State private var note: String
    @State private var serialNumber: String

    /// Neue, noch nicht persistierte Fotos.
    @State private var stagedImages: [UIImage] = []
    /// Bestehende Fotos, die beim Sichern gelöscht werden.
    @State private var photosToDelete: [ReceiptPhoto] = []
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showScanner = false
    @State private var showPDFImporter = false
    @State private var showPDFImportFailed = false
    @State private var showCameraDenied = false
    @State private var showPaywall = false
    @State private var showPhotoSaveFailed = false
    /// Preis/Datum wurden per Texterkennung vorbefüllt → Prüf-Hinweis unterm Kauf-Abschnitt.
    @State private var didPrefillFromReceipt = false

    @AppStorage("belegtresor.didRequestNotifications") private var didRequestNotifications = false

    private let calendar = Calendar.current

    init(item: PurchaseItem?) {
        self.item = item
        _name = State(initialValue: item?.name ?? "")
        _retailer = State(initialValue: item?.retailer ?? "")
        _purchaseDate = State(initialValue: item?.purchaseDate ?? .now)
        _priceText = State(initialValue: Self.initialPriceText(item?.price))
        _category = State(initialValue: item?.category ?? .other)
        _warrantyMonths = State(initialValue: item?.warrantyMonths ?? 24)
        _extraWarrantyMonths = State(initialValue: item?.extraWarrantyMonths ?? 0)
        _note = State(initialValue: item?.note ?? "")
        _serialNumber = State(initialValue: item?.serialNumber ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                purchaseSection
                warrantySection
                photoSection
                noteSection
            }
            .navigationTitle(item == nil ? Text("add.title") : Text("edit.title"))
            .navigationBarTitleDisplayMode(.inline)
            // Dezentes haptisches Tock, sobald ein Foto sicher in der Reihe liegt.
            .sensoryFeedback(.impact(weight: .light), trigger: stagedImages.count) { old, new in
                new > old
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(!isValid)
                        .accessibilityIdentifier("add.save")
                }
            }
            .paywall(isPresented: $showPaywall)
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    stagedImages.append(image)
                    showCamera = false
                } onCancel: {
                    showCamera = false
                }
                .ignoresSafeArea()
            }
            .fullScreenCover(isPresented: $showScanner) {
                DocumentScannerView { images in
                    showScanner = false
                    addReceiptImages(images)
                } onCancel: {
                    showScanner = false
                }
                .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showPDFImporter,
                          allowedContentTypes: [.pdf]) { result in
                importPDF(result)
            }
            .onChange(of: pickerItem) { _, newValue in
                guard let newValue else { return }
                Task { await loadPickedPhoto(newValue) }
            }
            .alert("camera.denied.title", isPresented: $showCameraDenied) {
                Button("common.openSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                Button("common.cancel", role: .cancel) {}
            } message: {
                Text("camera.denied.message")
            }
            .alert("photo.save.failed.title", isPresented: $showPhotoSaveFailed) {
                Button("common.ok", role: .cancel) { dismiss() }
            } message: {
                Text("photo.save.failed.message")
            }
            .alert("pdf.import.failed.title", isPresented: $showPDFImportFailed) {
                Button("common.ok", role: .cancel) {}
            } message: {
                Text("pdf.import.failed.message")
            }
        }
    }

    // MARK: - Sektionen

    private var purchaseSection: some View {
        Section {
            TextField("add.name", text: $name)
                .accessibilityIdentifier("add.name")
            TextField("add.retailer", text: $retailer)
            // Seriennummer: optional, aber für Reklamationen praktisch Pflicht (Audit S1).
            TextField("add.serialNumber", text: $serialNumber)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
                .accessibilityIdentifier("add.serialNumber")
            // Zukunftsdaten sind per Range UI-seitig unmöglich; `validate` prüft zusätzlich.
            DatePicker("add.purchaseDate", selection: $purchaseDate, in: ...Date.now,
                       displayedComponents: .date)
            TextField("add.price", text: $priceText)
                .keyboardType(.decimalPad)
            Picker("add.category", selection: $category) {
                ForEach(PurchaseCategory.allCases) { category in
                    Label(LocalizedStringKey(category.titleKey), systemImage: category.symbol)
                        .tag(category)
                }
            }
            .pickerStyle(.menu)
        } header: {
            Text("add.section.purchase")
        } footer: {
            if didPrefillFromReceipt {
                Label("add.prefilled.hint", systemImage: "sparkles")
            }
        }
    }

    private var warrantySection: some View {
        Section {
            Stepper(value: $warrantyMonths, in: 0...120) {
                HStack {
                    Text("add.warrantyMonths")
                    Spacer()
                    Text("add.months \(warrantyMonths)")
                        .foregroundStyle(.secondary)
                }
            }
            Stepper(value: $extraWarrantyMonths, in: 0...120) {
                HStack {
                    Text("add.extraWarranty")
                    Spacer()
                    Text("add.months \(extraWarrantyMonths)")
                        .foregroundStyle(.secondary)
                }
            }
            if warrantyMonths + extraWarrantyMonths > 0 {
                LabeledContent("add.warrantyEnd",
                               value: previewEnd.formatted(date: .abbreviated, time: .omitted))
            }
        } header: {
            Text("add.section.warranty")
        } footer: {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                if warrantyMonths + extraWarrantyMonths == 0 {
                    // 0 Monate = bewusst „Nur Beleg" (z. B. Steuerbeleg) — kein Ablauf, kein Archiv.
                    Text("add.receiptOnly.hint")
                }
                Text("add.extraWarranty.hint")
                // DE-Rechts-Hinweis (Gewährleistung vs. Herstellergarantie) — Pflicht.
                Text("warranty.legalHint")
            }
        }
    }

    private var photoSection: some View {
        Section("add.section.photos") {
            if !existingPhotos.isEmpty || !stagedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: StudioSpacing.sm) {
                        ForEach(existingPhotos) { photo in
                            existingThumbnail(photo)
                        }
                        ForEach(Array(stagedImages.enumerated()), id: \.offset) { index, image in
                            stagedThumbnail(image, index: index)
                        }
                    }
                    // Neues Beleg-Foto federt kurz und fest in die Reihe — kein Aufpoppen.
                    .animation(.spring(duration: 0.3), value: stagedImages.count)
                    .animation(.spring(duration: 0.3), value: photosToDelete.count)
                }
                .padding(.vertical, StudioSpacing.xs)
            }
            if DocumentScannerView.isSupported {
                // Primärweg: Scanner schneidet zu, entzerrt und befüllt Preis/Datum per OCR vor.
                Button {
                    scanReceiptTapped()
                } label: {
                    Label("photo.scanReceipt", systemImage: "doc.viewfinder")
                }
            } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                // Fallback (alte Geräte): rohes Kamerafoto wie bisher.
                Button {
                    takePhotoTapped()
                } label: {
                    Label("photo.takePhoto", systemImage: "camera")
                }
            }
            Button {
                importPDFTapped()
            } label: {
                Label("photo.importPDF", systemImage: "doc.richtext")
            }
            if photoLimitReached {
                // Free-Limit: 2. Foto ist Pro → Button öffnet die Paywall.
                Button {
                    showPaywall = true
                } label: {
                    Label("photo.pickPhoto", systemImage: "photo.on.rectangle")
                }
            } else {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("photo.pickPhoto", systemImage: "photo.on.rectangle")
                }
            }
        }
    }

    private var noteSection: some View {
        Section("add.section.note") {
            TextField("add.note", text: $note, axis: .vertical)
                .lineLimit(3...6)
        }
    }

    // MARK: - Thumbnails

    private func existingThumbnail(_ photo: ReceiptPhoto) -> some View {
        Group {
            if let itemID = item?.id,
               let image = ReceiptImageStore.load(itemID: itemID, fileName: photo.fileName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                missingThumbnail
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .contextMenu {
            Button(role: .destructive) {
                photosToDelete.append(photo)
            } label: {
                Label("common.delete", systemImage: "trash")
            }
        }
    }

    private func stagedThumbnail(_ image: UIImage, index: Int) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            // Einschieben leicht skaliert — wirkt wie „in den Tresor gelegt“.
            .transition(.scale(scale: 0.85).combined(with: .opacity))
            .contextMenu {
                Button(role: .destructive) {
                    if stagedImages.indices.contains(index) {
                        stagedImages.remove(at: index)
                    }
                } label: {
                    Label("common.delete", systemImage: "trash")
                }
            }
    }

    private var missingThumbnail: some View {
        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
            .fill(Color.studioSecondaryBackground)
            .overlay {
                Image(systemName: "photo.badge.exclamationmark")
                    .foregroundStyle(.secondary)
            }
    }

    // MARK: - Logik

    private var existingPhotos: [ReceiptPhoto] {
        (item?.photos ?? [])
            .filter { photo in !photosToDelete.contains { $0.id == photo.id } }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var photoCount: Int { existingPhotos.count + stagedImages.count }

    private var photoLimitReached: Bool {
        !subs.isPro && photoCount >= FreeLimits.maxPhotosPerItem
    }

    private var price: Decimal { Self.parsePrice(priceText) }

    private var isValid: Bool {
        WarrantyMath.validate(
            name: name,
            purchaseDate: purchaseDate,
            warrantyMonths: warrantyMonths,
            extraWarrantyMonths: extraWarrantyMonths,
            price: price,
            now: .now
        )
    }

    private var previewEnd: Date {
        WarrantyMath.warrantyEnd(purchaseDate: purchaseDate,
                                 months: warrantyMonths + extraWarrantyMonths,
                                 calendar: calendar)
    }

    private func takePhotoTapped() {
        if photoLimitReached {
            showPaywall = true
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            showCameraDenied = true
        default:
            // .authorized sofort; .notDetermined → System fragt beim Öffnen.
            showCamera = true
        }
    }

    private func scanReceiptTapped() {
        if photoLimitReached {
            showPaywall = true
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            showCameraDenied = true
        default:
            showScanner = true
        }
    }

    private func importPDFTapped() {
        if photoLimitReached {
            showPaywall = true
            return
        }
        showPDFImporter = true
    }

    private func importPDF(_ result: Result<URL, Error>) {
        guard let url = try? result.get() else { return }
        guard let pages = PDFReceiptImporter.renderPages(from: url) else {
            showPDFImportFailed = true
            return
        }
        addReceiptImages(pages)
    }

    /// Gescannte/importierte Seiten stagen (Free-Limit respektieren) und die erste Seite
    /// zur Vorbefüllung durch die Texterkennung schicken.
    private func addReceiptImages(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        let allowed = subs.isPro
            ? images.count
            : max(0, FreeLimits.maxPhotosPerItem - photoCount)
        stagedImages.append(contentsOf: images.prefix(allowed))
        if images.count > allowed {
            showPaywall = true
        }
        prefillFromReceipt(images[0])
    }

    /// Nur leere Felder befüllen — was der Nutzer getippt hat, gewinnt immer.
    /// Nur im Anlegen-Modus: beim Bearbeiten sind die Felder bewusst so, wie sie sind.
    private func prefillFromReceipt(_ image: UIImage) {
        guard item == nil else { return }
        Task {
            let extraction = await ReceiptOCR.recognize(in: image)
            guard !extraction.isEmpty else { return }
            var applied = false
            if let extractedPrice = extraction.price,
               priceText.trimmingCharacters(in: .whitespaces).isEmpty {
                priceText = NSDecimalNumber(decimal: extractedPrice).stringValue
                applied = true
            }
            if let extractedDate = extraction.purchaseDate,
               calendar.isDateInToday(purchaseDate),          // noch der Default von heute
               !calendar.isDateInToday(extractedDate) {
                purchaseDate = min(extractedDate, .now)
                applied = true
            }
            if applied {
                withAnimation { didPrefillFromReceipt = true }
            }
        }
    }

    @MainActor
    private func loadPickedPhoto(_ pickedItem: PhotosPickerItem) async {
        if let data = try? await pickedItem.loadTransferable(type: Data.self),
           let image = UIImage(data: data) {
            stagedImages.append(image)
        }
        pickerItem = nil
    }

    private func save() {
        let target: PurchaseItem
        if let item {
            target = item
            target.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            target.retailer = retailer.trimmingCharacters(in: .whitespacesAndNewlines)
            target.purchaseDate = purchaseDate
            target.price = price
            target.category = category
            target.warrantyMonths = warrantyMonths
            target.extraWarrantyMonths = extraWarrantyMonths
            target.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            target.serialNumber = serialNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            target = PurchaseItem(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                retailer: retailer.trimmingCharacters(in: .whitespacesAndNewlines),
                purchaseDate: purchaseDate,
                price: price,
                category: category,
                warrantyMonths: warrantyMonths,
                extraWarrantyMonths: extraWarrantyMonths,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                serialNumber: serialNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            context.insert(target)
        }

        // Markierte Fotos entfernen (Datei zuerst, dann Datensatz).
        for photo in photosToDelete {
            ReceiptImageStore.delete(itemID: target.id, fileName: photo.fileName)
            context.delete(photo)
        }

        // Neue Fotos persistieren: schlägt `save` fehl (z. B. Speicher voll), wird der Eintrag
        // OHNE das Foto gesichert — kein verwaister Datensatz.
        var photoSaveFailed = false
        for image in stagedImages {
            let photoID = UUID()
            do {
                let fileName = try ReceiptImageStore.save(image, itemID: target.id, photoID: photoID)
                let photo = ReceiptPhoto(id: photoID, fileName: fileName)
                photo.item = target
                context.insert(photo)
            } catch {
                photoSaveFailed = true
            }
        }

        try? context.save()

        // Erinnerungen neu planen + Widget aktualisieren. Die Notification-Berechtigung wird
        // GENAU EINMAL angefragt — nach dem ersten erfolgreich gespeicherten Eintrag.
        // Im UI-Smoke-Test unterdrückt, damit kein System-Dialog den Ablauf blockiert.
        let isUITest = CommandLine.arguments.contains("-uitest")
        let requestAuthorization = !didRequestNotifications && !isUITest
        if requestAuthorization { didRequestNotifications = true }
        let allItems = (try? context.fetch(FetchDescriptor<PurchaseItem>())) ?? []
        WidgetBridge.update(items: allItems)
        Task {
            if requestAuthorization {
                await NotificationManager.requestAuthorization()
            }
            await NotificationScheduler.rescheduleAll(items: allItems)
        }

        Haptics.success()
        // Erfolgsmoment: ein NEUER Kauf liegt sicher im Tresor → seltene Bitte um eine Bewertung
        // (RatingInvite: ab dem 3. neuen Eintrag, dann frühestens nach 120 Tagen; nie in Tests).
        if item == nil { RatingInvite.newEntrySecured() }
        if photoSaveFailed {
            showPhotoSaveFailed = true   // Alert; dismiss folgt auf OK
        } else {
            dismiss()
        }
    }

    // MARK: - Preis-Parsing (leer/unlesbar = 0)

    /// Delegiert an `PriceParser` — versteht DE- und EN-Schreibweise inkl. Tausendertrennern.
    /// (Vorher machte "1.234,56" aus der Zwischenablage 1.234 — Faktor 1000 daneben.)
    static func parsePrice(_ text: String) -> Decimal {
        PriceParser.parse(text) ?? 0
    }

    private static func initialPriceText(_ price: Decimal?) -> String {
        guard let price, price != 0 else { return "" }
        return NSDecimalNumber(decimal: price).stringValue
    }
}
