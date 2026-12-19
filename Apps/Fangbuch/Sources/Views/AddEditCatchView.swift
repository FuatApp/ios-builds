import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import StudioKit

/// Sheet zum Erfassen/Bearbeiten eines Fangs (§6.3) — auf 30-Sekunden-Erfassung optimiert.
/// Reihenfolge fix: Art → Anzahl → Gewässer → Datum → Maße → Köder → Foto → Wetter → Notizen.
struct AddEditCatchView: View {
    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.dismiss) private var dismiss

    @Query(sort: [SortDescriptor(\Water.name)]) private var waters: [Water]
    @Query(sort: [SortDescriptor(\Catch.date, order: .reverse)]) private var allCatches: [Catch]

    /// Zuletzt gewähltes Gewässer (§6.3.3).
    @AppStorage("fangbuch.lastWaterID") private var lastWaterID = ""

    /// nil = neuer Fang; sonst Edit-Modus.
    private let existingEntry: Catch?

    @State private var speciesName: String
    @State private var count: Int
    @State private var selectedWaterID: UUID?
    @State private var date: Date
    @State private var lengthText: String
    @State private var weightText: String
    @State private var weightUnit: WeightUnit
    @State private var bait: String
    @State private var notes: String
    @State private var photoData: Data?
    @State private var weather: WeatherCondition?
    @State private var airTemp: Int?

    @State private var showNewWaterAlert = false
    @State private var newWaterName = ""
    @State private var showCamera = false
    @State private var showPhotosPicker = false
    @State private var photosItem: PhotosPickerItem?
    @State private var showPhotoPaywall = false
    @State private var showLimitPaywall = false

    enum WeightUnit: String, CaseIterable {
        case grams
        case kilograms
    }

    init(entry: Catch? = nil) {
        self.existingEntry = entry
        _speciesName = State(initialValue: entry?.speciesName ?? "")
        _count = State(initialValue: entry?.count ?? 1)
        _selectedWaterID = State(initialValue: entry?.water?.id)
        _date = State(initialValue: entry?.date ?? .now)
        if let length = entry?.lengthCm {
            _lengthText = State(initialValue: length
                .formatted(.number.precision(.fractionLength(0...1)).grouping(.never)))
        } else {
            _lengthText = State(initialValue: "")
        }
        if let grams = entry?.weightGrams, grams >= 1000 {
            _weightText = State(initialValue: (Double(grams) / 1000)
                .formatted(.number.precision(.fractionLength(0...2)).grouping(.never)))
            _weightUnit = State(initialValue: .kilograms)
        } else if let grams = entry?.weightGrams {
            _weightText = State(initialValue: "\(grams)")
            _weightUnit = State(initialValue: .grams)
        } else {
            _weightText = State(initialValue: "")
            _weightUnit = State(initialValue: .grams)
        }
        _bait = State(initialValue: entry?.bait ?? "")
        _notes = State(initialValue: entry?.notes ?? "")
        _photoData = State(initialValue: entry?.photoData)
        _weather = State(initialValue: entry?.weather)
        _airTemp = State(initialValue: entry?.airTempCelsius)
    }

    private var selectedWater: Water? {
        waters.first { $0.id == selectedWaterID }
    }

    private var canSave: Bool {
        !speciesName.trimmingCharacters(in: .whitespaces).isEmpty && selectedWater != nil
    }

    /// B3: Hinweis aus den NUTZER-Regeln des gewählten Gewässers — dezent, nie blockierend.
    private var ruleHint: SpeciesRuleHint? {
        guard let water = selectedWater else { return nil }
        let rules = water.speciesRules.map(\.ruleInput)
        guard !rules.isEmpty else { return nil }
        guard let hint = SpeciesRuleCheck.hint(
            species: speciesName, date: date,
            lengthCm: CatchFormatters.parseLengthCm(lengthText),
            rules: rules) else { return nil }
        // Nur zeigen, wenn die Regel etwas Anzeigbares trägt.
        let rule = hint.rule
        guard rule.minLengthCm != nil
                || (rule.closedFrom != nil && rule.closedTo != nil) else { return nil }
        return hint
    }

    /// Chips der zuletzt verwendeten Köder (max. 8, aus bestehenden Fängen, §4.1).
    private var recentBaits: [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for entry in allCatches {
            guard let bait = entry.bait?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !bait.isEmpty else { continue }
            let key = bait.lowercased()
            if seen.insert(key).inserted {
                result.append(bait)
                if result.count == 8 { break }
            }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                speciesSection
                countAndWaterSection
                dateSection
                measurementsSection
                if let hint = ruleHint {
                    ruleHintSection(hint)
                }
                baitSection
                photoSection
                weatherSection
                notesSection
            }
            .navigationTitle(existingEntry == nil
                             ? Text("catch.add.title") : Text("catch.edit.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                        .accessibilityIdentifier("catch.add.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("catch.add.save")
                }
            }
            .alert("catch.field.newWater", isPresented: $showNewWaterAlert) {
                TextField("water.field.name", text: $newWaterName)
                Button("common.cancel", role: .cancel) { newWaterName = "" }
                Button("common.save") { createInlineWater() }
            }
            .sheet(isPresented: $showCamera) {
                CameraContainer(
                    onImage: { image in
                        photoData = CatchPhoto.jpeg(from: image)
                        showCamera = false
                    },
                    onPickFromLibrary: {
                        showCamera = false
                        showPhotosPicker = true
                    },
                    onCancel: { showCamera = false }
                )
            }
            // PhotosPicker läuft out-of-process → keine Permission nötig (§7).
            .photosPicker(isPresented: $showPhotosPicker, selection: $photosItem,
                          matching: .images)
            .onChange(of: photosItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        // HEIC/riesige Fotos: immer nach JPEG konvertieren + verkleinern (§14).
                        photoData = CatchPhoto.jpeg(from: image)
                    }
                    photosItem = nil
                }
            }
            .paywall(isPresented: $showPhotoPaywall)
            .paywall(isPresented: $showLimitPaywall)
            .onAppear {
                guard existingEntry == nil, selectedWaterID == nil else { return }
                if let uuid = UUID(uuidString: lastWaterID),
                   waters.contains(where: { $0.id == uuid }) {
                    selectedWaterID = uuid
                } else if let first = waters.first, waters.count == 1 {
                    selectedWaterID = first.id
                } else if waters.isEmpty {
                    // 0 Gewässer: direkt der Inline-Flow — nie ein leerer Pflicht-Picker (§14).
                    showNewWaterAlert = true
                }
            }
        }
    }

    // MARK: - Sections

    private var speciesSection: some View {
        Section("catch.field.species") {
            TextField("catch.field.species", text: $speciesName)
                .accessibilityIdentifier("catch.add.species")
                .onChange(of: speciesName) { _, new in
                    if new.count > 60 { speciesName = String(new.prefix(60)) }
                }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: StudioSpacing.sm) {
                    ForEach(SpeciesSuggestion.all) { suggestion in
                        Button {
                            speciesName = suggestion.localizedName
                            Haptics.selection()
                        } label: {
                            Text(verbatim: suggestion.localizedName)
                                .font(.studioCaption)
                                .padding(.horizontal, StudioSpacing.sm + 2)
                                .padding(.vertical, 5)
                                .background(Color.studioSecondaryBackground,
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(suggestion.chipIdentifier)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var countAndWaterSection: some View {
        Section {
            Stepper(value: $count, in: 1...99) {
                HStack {
                    Text("catch.field.count")
                    Spacer()
                    Text(verbatim: "\(count)")
                        .foregroundStyle(.secondary)
                }
            }
            Picker("catch.field.water", selection: $selectedWaterID) {
                ForEach(waters) { water in
                    Text(verbatim: water.name).tag(Optional(water.id))
                }
            }
            .accessibilityIdentifier("catch.add.water")
            Button("catch.field.newWater") {
                showNewWaterAlert = true
            }
            .accessibilityIdentifier("catch.add.newWater")
        }
    }

    private var dateSection: some View {
        Section {
            // Fang in der Zukunft durch Picker-Range unmöglich (§14).
            DatePicker("catch.field.date", selection: $date, in: ...Date.now)
        }
    }

    private var measurementsSection: some View {
        Section {
            HStack {
                Text("catch.field.length")
                Spacer()
                TextField(text: $lengthText, prompt: Text(verbatim: "45,5")) {
                    Text("catch.field.length")
                }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 100)
            }
            HStack {
                Text("catch.field.weight")
                Spacer()
                TextField(text: $weightText, prompt: Text(verbatim: "0")) {
                    Text("catch.field.weight")
                }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
                Picker("catch.field.weight", selection: $weightUnit) {
                    Text(verbatim: "g").tag(WeightUnit.grams)
                    Text(verbatim: "kg").tag(WeightUnit.kilograms)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 100)
            }
        }
    }

    /// B3: „Laut DEINEN Regeln …" — reine Info aus den eigenen Einträgen, hebt aktive
    /// Schonzeit/Untermaß orange hervor, blockiert aber NIE das Speichern.
    private func ruleHintSection(_ hint: SpeciesRuleHint) -> some View {
        Section {
            VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                Text("catch.ruleHint.title \(selectedWater?.name ?? "")")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("catch.add.ruleHint")
                if let from = hint.rule.closedFrom, let to = hint.rule.closedTo {
                    Label {
                        Text("catch.ruleHint.closed \(from.formatted()) \(to.formatted())")
                    } icon: {
                        Image(systemName: "calendar.badge.exclamationmark")
                    }
                    .font(.studioBody)
                    .foregroundStyle(hint.closedSeasonActive ? Color.orange : Color.secondary)
                }
                if let minLength = hint.rule.minLengthCm {
                    Label {
                        Text("catch.ruleHint.minSize \(CatchFormatters.lengthText(cm: minLength))")
                    } icon: {
                        Image(systemName: "ruler")
                    }
                    .font(.studioBody)
                    .foregroundStyle(hint.belowMinimumLength ? Color.orange : Color.secondary)
                }
            }
        } footer: {
            // §0.1: Deine eigenen Angaben — die App prüft keine amtlichen Regeln.
            Text("catch.ruleHint.footer")
        }
    }

    private var baitSection: some View {
        Section("catch.field.bait") {
            TextField("catch.field.bait", text: $bait)
                .onChange(of: bait) { _, new in
                    if new.count > 60 { bait = String(new.prefix(60)) }
                }
            if !recentBaits.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: StudioSpacing.sm) {
                        ForEach(recentBaits, id: \.self) { suggestion in
                            Button {
                                bait = suggestion
                                Haptics.selection()
                            } label: {
                                Text(verbatim: suggestion)
                                    .font(.studioCaption)
                                    .padding(.horizontal, StudioSpacing.sm + 2)
                                    .padding(.vertical, 5)
                                    .background(Color.studioSecondaryBackground,
                                                in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var photoSection: some View {
        Section("catch.field.photo") {
            if subs.isPro {
                if let photoData, let image = UIImage(data: photoData) {
                    HStack {
                        Spacer()
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 120, height: 90)
                            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm,
                                                        style: .continuous))
                        Spacer()
                    }
                }
                Menu {
                    Button {
                        showPhotosPicker = true
                    } label: {
                        Label("catch.photo.library", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        showCamera = true
                    } label: {
                        Label("catch.photo.camera", systemImage: "camera.fill")
                    }
                } label: {
                    // Explizites if/else: ein ternäres String-Literal würde als
                    // unlokalisierter String inferiert (nicht als LocalizedStringKey).
                    if photoData == nil {
                        Label("catch.photo.add", systemImage: "photo.badge.plus")
                    } else {
                        Label("catch.photo.change", systemImage: "photo.badge.plus")
                    }
                }
                if photoData != nil {
                    Button(role: .destructive) {
                        photoData = nil
                    } label: {
                        Label("catch.photo.remove", systemImage: "trash")
                    }
                }
            } else {
                // Foto hinzufügen = Pro (§8): Lock-Zeile → Paywall.
                Button {
                    showPhotoPaywall = true
                } label: {
                    Label("catch.photo.pro", systemImage: "lock.fill")
                }
                .accessibilityIdentifier("catch.add.photoPro")
            }
        }
    }

    private var weatherSection: some View {
        Section("catch.field.weather") {
            HStack(spacing: StudioSpacing.sm) {
                ForEach(WeatherCondition.allCases, id: \.rawValue) { condition in
                    Button {
                        // Erneutes Tippen wählt ab (§6.3.8).
                        weather = (weather == condition) ? nil : condition
                        Haptics.selection()
                    } label: {
                        Image(systemName: condition.systemImage)
                            .font(.title3)
                            .frame(width: 40, height: 40)
                            .background(
                                weather == condition
                                ? Color.accentColor.opacity(0.2)
                                : Color.studioSecondaryBackground,
                                in: RoundedRectangle(cornerRadius: StudioRadius.sm,
                                                     style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            Stepper {
                HStack {
                    Text("catch.field.temp")
                    Spacer()
                    Text(verbatim: tempText)
                        .foregroundStyle(.secondary)
                    if airTemp != nil {
                        Button {
                            airTemp = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } onIncrement: {
                airTemp = min(45, (airTemp ?? 14) + 1)
            } onDecrement: {
                airTemp = max(-20, (airTemp ?? 16) - 1)
            }
        }
    }

    private var notesSection: some View {
        Section("catch.field.notes") {
            TextField("catch.field.notes", text: $notes, axis: .vertical)
                .lineLimit(3...6)
                .onChange(of: notes) { _, new in
                    if new.count > 300 { notes = String(new.prefix(300)) }
                }
        }
    }

    private var tempText: String {
        if let airTemp {
            return "\(airTemp) °C"
        }
        return "–"
    }

    // MARK: - Aktionen

    private func createInlineWater() {
        let trimmed = newWaterName.trimmingCharacters(in: .whitespacesAndNewlines)
        newWaterName = ""
        guard !trimmed.isEmpty else { return }
        let water = Water(name: trimmed)
        context.insert(water)
        selectedWaterID = water.id
    }

    private func save() {
        guard let water = selectedWater else { return }
        let trimmedSpecies = speciesName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSpecies.isEmpty else { return }

        // Free-Limit NUR beim Anlegen (§5.4): Jahr = Kalenderjahr des GEWÄHLTEN Fangdatums.
        if existingEntry == nil, !subs.isPro,
           FreeLimit.blocksNewEntry(on: date, existing: allCatches.map(\.statsInput)) {
            showLimitPaywall = true
            return
        }

        let lengthValue = CatchFormatters.parseLengthCm(lengthText)
        let gramsValue: Int?
        switch weightUnit {
        case .grams: gramsValue = CatchFormatters.gramsFromGramInput(weightText)
        case .kilograms: gramsValue = CatchFormatters.gramsFromKilogramInput(weightText)
        }
        let trimmedBait = bait.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        // B1: Fang automatisch dem Ausflug am selben Kalendertag + Gewässer zuordnen.
        // Wird bei jedem Speichern neu ermittelt (Datum/Gewässer könnten sich geändert haben).
        let matchedTrip = matchingTrip(for: water, on: date)

        let isNewCatch = existingEntry == nil
        if let entry = existingEntry {
            entry.speciesName = trimmedSpecies
            entry.count = count
            entry.date = date
            entry.lengthCm = lengthValue
            entry.weightGrams = gramsValue
            entry.bait = trimmedBait.isEmpty ? nil : trimmedBait
            entry.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
            entry.photoData = photoData
            entry.weather = weather
            entry.airTempCelsius = airTemp
            entry.water = water
            entry.trip = matchedTrip
        } else {
            let entry = Catch(speciesName: trimmedSpecies,
                              count: count,
                              date: date,
                              lengthCm: lengthValue,
                              weightGrams: gramsValue,
                              bait: trimmedBait.isEmpty ? nil : trimmedBait,
                              notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                              photoData: photoData,
                              weatherRaw: weather?.rawValue,
                              airTempCelsius: airTemp,
                              water: water,
                              trip: matchedTrip)
            context.insert(entry)
        }
        lastWaterID = water.id.uuidString
        Haptics.success()
        dismiss()
        // Erfolgsmoment: ein neuer Fang ist im Buch (Bearbeiten zählt nicht). Regel: LandingReviewRule.
        if isNewCatch { LandingReview.shared.landed() }
    }

    /// Jüngster Ausflug am selben Kalendertag + Gewässer; nil ohne Treffer.
    private func matchingTrip(for water: Water, on date: Date) -> Trip? {
        let calendar = Calendar.current
        return water.trips
            .filter { calendar.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date > $1.date }
            .first
    }
}

// MARK: - Arten-Chips (§6.3.1 — reine UI-Vorschläge, kein Datenmodell)

struct SpeciesSuggestion: Identifiable {
    /// Localizable-Key, z. B. `species.pike`.
    let id: String

    var localizedName: String {
        // Konvention: Key erst als String materialisieren, nie Literal-Interpolation.
        NSLocalizedString(id, comment: "")
    }

    /// Stabile Accessibility-ID, z. B. `catch.add.chip.pike`.
    var chipIdentifier: String {
        let suffix = id.replacingOccurrences(of: "species.", with: "")
        return "catch.add.chip." + suffix
    }

    static let all: [SpeciesSuggestion] = [
        .init(id: "species.pike"),
        .init(id: "species.zander"),
        .init(id: "species.perch"),
        .init(id: "species.carp"),
        .init(id: "species.trout"),
        .init(id: "species.rainbowTrout"),
        .init(id: "species.eel"),
        .init(id: "species.catfish"),
        .init(id: "species.tench"),
        .init(id: "species.bream"),
        .init(id: "species.roach"),
        .init(id: "species.chub"),
        .init(id: "species.barbel"),
        .init(id: "species.cod"),
        .init(id: "species.herring"),
        .init(id: "species.mackerel")
    ]
}
