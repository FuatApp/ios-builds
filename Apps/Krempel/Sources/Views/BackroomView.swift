import SwiftUI
import KrempelCore

/// Einstellungen: Schriftgröße, Haptik, Ton, Krempel Pro / Wiederherstellen, Werbung (nur Gratis),
/// Datenschutz/AGB/EULA.
struct BackroomView: View {
    @EnvironmentObject private var prefs: KrempelPrefs
    @EnvironmentObject private var shop: ProShop
    @EnvironmentObject private var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $prefs.textSize) {
                        ForEach(KrempelPrefs.TextSize.allCases) { size in
                            Text(size.titleKey).tag(size)
                        }
                    } label: {
                        Text("backroom.text")
                    }
                    .accessibilityIdentifier("backroom.text")
                    Toggle(isOn: $prefs.haptics) { Text("backroom.haptics") }
                        .tint(Fleamark.moss)
                        .accessibilityIdentifier("backroom.haptics")
                    Toggle(isOn: $prefs.sound) { Text("backroom.sound") }
                        .tint(Fleamark.moss)
                        .accessibilityIdentifier("backroom.sound")
                } header: {
                    Text("backroom.game")
                }

                Section {
                    if shop.proInHand {
                        Label("backroom.pro.owned", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Fleamark.moss)
                    } else {
                        Button {
                            dismiss()
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 350_000_000)
                                session.showPaywall = true
                            }
                        } label: {
                            Text("backroom.pro.open")
                        }
                        .accessibilityIdentifier("backroom.pro")
                    }
                    Button {
                        Task { await shop.restorePro() }
                    } label: {
                        Text("ticket.restore")
                    }
                    .disabled(shop.ringing)
                    .accessibilityIdentifier("backroom.restore")
                } header: {
                    Text("backroom.pro")
                }

                CrierSettingsRows()

                Section {
                    Link(destination: FinePrint.privacy) { Text("legal.privacy") }
                        .accessibilityIdentifier("backroom.privacy")
                    Link(destination: FinePrint.terms) { Text("legal.terms") }
                        .accessibilityIdentifier("backroom.terms")
                    Link(destination: FinePrint.standardEULA) { Text("legal.eula") }
                        .accessibilityIdentifier("backroom.eula")
                    Text("backroom.font")
                        .font(.footnote)
                        .foregroundStyle(Fleamark.inkSoft)
                        .accessibilityIdentifier("backroom.font")
                } header: {
                    Text("backroom.legal")
                } footer: {
                    Text(verbatim: "Krempel \(Self.version)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Fleamark.paper)
            .navigationTitle(Text("backroom.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("plain.done")
                    }
                    .accessibilityIdentifier("backroom.done")
                }
            }
            .alert(Text("purchase.note"), isPresented: Binding(get: { shop.note != nil },
                                                                set: { if !$0 { shop.note = nil } })) {
                Button("plain.ok", role: .cancel) { shop.note = nil }
            } message: {
                Text(shop.note ?? "")
            }
        }
        .accessibilityIdentifier("backroom.root")
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
