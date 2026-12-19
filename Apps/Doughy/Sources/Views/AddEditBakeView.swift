import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import StudioKit

/// Brot anlegen/bearbeiten: Titel, Datum, Sterne, Krumen-Notizen, Hydration, Foto
/// (Kamera ODER Fotomediathek — PhotosPicker läuft out-of-process, keine Permission nötig).
struct AddEditBakeView: View {
    let bake: Bake?
    /// Vorbelegte Hydration (Rechner-Shortcut „als Backen speichern").
    var prefilledHydration: Double?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    // `== false` statt `!` — #Predicate-Falle bei Bool-Negation.
    @Query(filter: #Predicate<Starter> { $0.isArchived == false }, sort: \Starter.createdAt)
    private var starters: [Starter]
    @AppStorage("doughy.selectedStarterID") private var selectedIDString = ""

    @State private var title = ""
    @State private var date = Date.now
    @State private var rating = 4
    @State private var crumbNotes = ""
    @State private var hydrationText = ""
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showPhotosPicker = false
    @State private var showDeleteConfirm = false

    init(bake: Bake?, prefilledHydration: Double? = nil) {
        self.bake = bake
        self.prefilledHydration = prefilledHydration
        if let bake {
            _title = State(initialValue: bake.title)
            _date = State(initialValue: bake.date)
            _rating = State(initialValue: bake.rating)
            _crumbNotes = State(initialValue: bake.crumbNotes ?? "")
            _hydrationText = State(initialValue: bake.hydrationPercent
                .map { String(Int($0.rounded())) } ?? "")
            _photoData = State(initialValue: bake.photoData)
        } else if let prefilledHydration {
            _hydrationText = State(initialValue: String(Int(prefilledHydration.rounded())))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("bake.form.titleField", text: $title)
                        .accessibilityIdentifier("bake.form.titleField")
                    DatePicker("bake.form.date", selection: $date, in: ...Date.now,
                               displayedComponents: .date)
                    ratingRow
                } header: {
                    Text("bake.form.section.bread")
                }

                Section {
                    photoSection
                } header: {
                    Text("bake.form.section.photo")
                }

                Section {
                    TextField("bake.form.hydration", text: $hydrationText)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("bake.form.hydration")
                    TextField("bake.form.crumbNotes", text: $crumbNotes, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("bake.form.crumbNotes")
                } header: {
                    Text("bake.form.section.notes")
                }

                if bake != nil {
                    Section {
                        Button("bake.delete", role: .destructive) {
                            showDeleteConfirm = true
                        }
                        .accessibilityIdentifier("bake.form.delete")
                    }
                }
            }
            .navigationTitle(bake == nil ? "bake.add.title" : "bake.edit.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("bake.form.save")
                }
            }
            .confirmationDialog("bake.delete.confirm", isPresented: $showDeleteConfirm,
                                titleVisibility: .visible) {
                Button("common.delete", role: .destructive) { deleteBake() }
                Button("common.cancel", role: .cancel) {}
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraContainer { image in
                    photoData = BakePhoto.jpeg(from: image)
                    showCamera = false
                } onPickFromLibrary: {
                    showCamera = false
                    showPhotosPicker = true
                } onCancel: {
                    showCamera = false
                }
            }
            .photosPicker(isPresented: $showPhotosPicker, selection: $photoItem,
                          matching: .images)
            .onChange(of: photoItem) {
                guard let photoItem else { return }
                Task {
                    if let data = try? await photoItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        photoData = BakePhoto.jpeg(from: image)
                    }
                    self.photoItem = nil
                }
            }
        }
    }

    private var ratingRow: some View {
        HStack {
            Text("bake.form.rating")
            Spacer()
            ForEach(1...5, id: \.self) { star in
                Button {
                    rating = star
                    Haptics.selection()
                } label: {
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .foregroundStyle(star <= rating ? Color.yellow : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bake.form.rating.\(star)")
                .accessibilityLabel(Text("bake.form.rating.star \(star)"))
                .accessibilityAddTraits(star <= rating ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("bake.form.rating"))
    }

    @ViewBuilder
    private var photoSection: some View {
        if let photoData, let image = UIImage(data: photoData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(height: 180)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                .listRowInsets(EdgeInsets())
            Button("bake.photo.remove", role: .destructive) {
                self.photoData = nil
            }
        } else {
            Button {
                showCamera = true
            } label: {
                Label("bake.photo.camera", systemImage: "camera")
            }
            .accessibilityIdentifier("bake.photo.camera")
            Button {
                showPhotosPicker = true
            } label: {
                Label("bake.photo.library", systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("bake.photo.library")
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = crumbNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let hydration = Double(hydrationText).flatMap { $0 > 0 && $0 <= 200 ? $0 : nil }

        if let bake {
            bake.title = trimmedTitle
            bake.date = date
            bake.rating = rating
            bake.crumbNotes = trimmedNotes.isEmpty ? nil : trimmedNotes
            bake.hydrationPercent = hydration
            bake.photoData = photoData
        } else {
            let starter = starters.first { $0.id.uuidString == selectedIDString }
                ?? starters.first
            let new = Bake(date: date,
                           title: trimmedTitle,
                           rating: rating,
                           crumbNotes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                           photoData: photoData,
                           hydrationPercent: hydration,
                           starter: starter)
            context.insert(new)
        }
        try? context.save()
        Haptics.success()
        // Neues, gut bewertetes Brot = Backerfolg; OvenCheer entscheidet, ob (selten) gefragt wird.
        if bake == nil { OvenCheer.celebrate(.loaf(stars: rating)) }
        dismiss()
    }

    private func deleteBake() {
        guard let bake else { return }
        context.delete(bake)
        try? context.save()
        dismiss()
    }
}
