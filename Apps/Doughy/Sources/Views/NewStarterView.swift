import SwiftUI
import SwiftData
import StudioKit

/// Starter anlegen: Name (mit lustigen, lokalisierten Vorschlägen), Geburtsdatum
/// (rückdatierbar — „er lebt schon 3 Jahre"), Mehlsorte, Ort.
struct NewStarterView: View {
    var onCreate: ((Starter) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var birthday = Date.now
    @State private var flourKind: FlourKind = .rye
    @State private var location: StarterLocation = .counter

    /// Lokalisiert („Herbert, Brunhilde, … Clint Yeastwood") — kommagetrennt in den Strings.
    private var suggestions: [String] {
        NSLocalizedString("starter.nameSuggestions", comment: "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("starter.form.name", text: $name)
                        .accessibilityIdentifier("starter.form.name")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: StudioSpacing.sm) {
                            ForEach(suggestions, id: \.self) { suggestion in
                                Button {
                                    name = suggestion
                                    Haptics.selection()
                                } label: {
                                    Text(verbatim: suggestion)
                                        .font(.studioCaption)
                                        .padding(.horizontal, StudioSpacing.sm)
                                        .padding(.vertical, StudioSpacing.xs)
                                        .background(Capsule().fill(Color.studioSecondaryBackground))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("starter.form.suggestion.\(suggestion)")
                            }
                        }
                        .padding(.vertical, StudioSpacing.xs)
                    }
                } header: {
                    Text("starter.form.section.name")
                } footer: {
                    Text("starter.form.name.footer")
                }

                Section {
                    DatePicker("starter.form.birthday", selection: $birthday,
                               in: ...Date.now, displayedComponents: .date)
                        .accessibilityIdentifier("starter.form.birthday")
                } footer: {
                    Text("starter.form.birthday.footer")
                }

                Section {
                    Picker("starter.form.flour", selection: $flourKind) {
                        ForEach(FlourKind.allCases, id: \.self) { kind in
                            Text(LocalizedStringKey(kind.localizedKey)).tag(kind)
                        }
                    }
                    Picker("starter.form.location", selection: $location) {
                        Text("location.counter").tag(StarterLocation.counter)
                        Text("location.fridge").tag(StarterLocation.fridge)
                    }
                } footer: {
                    Text(location == .fridge
                         ? "starter.location.fridge.footer"
                         : "starter.location.counter.footer")
                }
            }
            .navigationTitle("starter.form.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("starter.form.save")
                }
            }
        }
    }

    private func save() {
        let starter = Starter(name: name.trimmingCharacters(in: .whitespaces),
                              createdAt: birthday,
                              flourKind: flourKind,
                              location: location,
                              lastFedAt: .now)
        context.insert(starter)
        try? context.save()
        Haptics.success()
        onCreate?(starter)
        dismiss()
    }
}
