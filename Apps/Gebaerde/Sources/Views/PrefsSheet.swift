import SwiftUI
import GebaerdeCore

struct PrefsSheet: View {
    @EnvironmentObject private var model: FingraModel
    @EnvironmentObject private var store: FingraPurchases
    @Environment(\.dismiss) private var dismiss
    @State private var paywall = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $model.alphabet) {
                        ForEach(Alphabet.allCases, id: \.self) { a in
                            Text(a.longName).tag(a)
                        }
                    } label: {
                        Text("prefs.alphabet")
                    }
                    Toggle("prefs.mirror", isOn: $model.mirrorReference)
                        .tint(PetrolPaper.petrol)
                        .accessibilityIdentifier("prefs.mirror")
                } footer: {
                    Text("prefs.mirror.footer")
                }

                Section {
                    LabeledContent {
                        Text(model.calibration == nil ? LocalizedStringKey("prefs.calibration.none")
                                                      : LocalizedStringKey("prefs.calibration.set"))
                    } label: {
                        Text("prefs.calibration")
                    }
                    if model.calibration != nil {
                        Button("calibrate.reset", role: .destructive) { model.calibration = nil }
                    }
                }

                Section {
                    if store.isPro {
                        Label("prefs.pro.active", systemImage: "checkmark.seal")
                            .accessibilityIdentifier("prefs.pro.active")
                        Link(destination: FingraLinks.manageSubscriptions) { Text("prefs.manage") }
                    } else {
                        Button { paywall = true } label: { Text("prefs.pro.get") }
                            .accessibilityIdentifier("prefs.pro.get")
                    }
                    Button { Task { await store.recoverPurchases() } } label: { Text("pass.restore") }
                        .accessibilityIdentifier("prefs.restore")
                } header: {
                    Text(verbatim: "Fingra Pro")
                }

                PlacardPreference()

                Section {
                    Link(destination: FingraLinks.privacy) { Text("pass.privacy") }
                        .accessibilityIdentifier("prefs.privacy")
                    Link(destination: FingraLinks.terms) { Text("pass.terms") }
                        .accessibilityIdentifier("prefs.terms")
                    Link(destination: FingraLinks.mailbox) { Text("prefs.contact") }
                } header: {
                    Text("prefs.legal")
                } footer: {
                    Text("prefs.about")
                }
            }
            .scrollContentBackground(.hidden)
            .background(PetrolPaper.paper.ignoresSafeArea())
            .navigationTitle(Text("prefs.title"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("ui.done") { dismiss() }
                        .accessibilityIdentifier("prefs.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("prefs.root")
        .sheet(isPresented: $paywall) { PassSheet() }
        .alert(Text(verbatim: "Fingra"), isPresented: Binding(get: { store.message != nil },
                                                             set: { if !$0 { store.message = nil } })) {
            Button("ui.ok") { store.message = nil }
        } message: {
            Text(verbatim: store.message ?? "")
        }
    }
}
