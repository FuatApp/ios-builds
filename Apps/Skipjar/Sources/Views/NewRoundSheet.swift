import JarCore
import SwiftUI

/// Weitere Runde anlegen (Gratis: nur wenn keine offen ist; eigene Runde mit Name und Länge nur Pro).
struct NewRoundSheet: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(\.dismiss) private var dismiss

    @State private var vice = Vice.sugar
    @State private var stretch = Stretch.thirty
    @State private var label = ""
    @State private var openLength = 21.0
    @State private var proOpen = false

    var body: some View {
        NavigationStack {
            Form {
                Section("newround.what") {
                    Picker("newround.what", selection: $vice) {
                        ForEach(Vice.allCases, id: \.self) { option in
                            Text(Phrase.lookup("vice.\(option.rawValue).title")).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    if vice == .custom {
                        TextField("newround.label", text: $label)
                    }
                }
                Section("newround.when") {
                    Picker("newround.when", selection: $stretch) {
                        ForEach(Stretch.allCases, id: \.self) { option in
                            Text(Phrase.lookup("stretch.\(option.rawValue).title")).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    if stretch == .open {
                        Stepper(value: $openLength, in: 3...120, step: 1) {
                            Text(Phrase.format("newround.length", Int(openLength)))
                        }
                    }
                    let window = Season.window(stretch, from: pantry.today, openLength: Int(openLength))
                    Text(DayText.span(window.start, length: window.length)).font(.footnote)
                }
                if !GratisLimits.allows(stretch, vice: vice, pro: till.ownsPro) {
                    Section {
                        Button("newround.pro") { proOpen = true }
                    } footer: {
                        Text("newround.pro.hint")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarInk.aubergine.ignoresSafeArea())
            .navigationTitle(Text("jar.new"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("act.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("newround.create") {
                        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
                        pantry.openRound(vice: vice, stretch: stretch, openLength: Int(openLength),
                                         label: vice == .custom && !name.isEmpty ? String(name.prefix(24)) : nil)
                        dismiss()
                    }
                    .disabled(!GratisLimits.allows(stretch, vice: vice, pro: till.ownsPro)
                              || !GratisLimits.mayOpenRound(openRounds: pantry.openRounds.count, pro: till.ownsPro))
                }
            }
            .sheet(isPresented: $proOpen) { ProReceipt() }
        }
    }
}
