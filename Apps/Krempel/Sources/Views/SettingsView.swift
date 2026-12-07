import SwiftUI
import KrempelCore

/// Einstellungen: Schriftgröße, Haptik, Ton, Krempel Pro / Wiederherstellen, Werbung (nur Gratis),
/// Datenschutz/AGB/EULA.
struct SettingsView: View {
    @EnvironmentObject private var prefs: Prefs
    @EnvironmentObject private var shop: ProShop
    @EnvironmentObject private var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $prefs.textSize) {
                        ForEach(Prefs.TextSize.allCases) { size in
                            Text(size.titleKey).tag(size)
                        }
                    } label: {
                        Text("settings.text")
                    }
                    .accessibilityIdentifier("settings.text")
                    Toggle(isOn: $prefs.haptics) { Text("settings.haptics") }
                        .tint(Fleamark.moss)
                        .accessibilityIdentifier("settings.haptics")
                    Toggle(isOn: $prefs.sound) { Text("settings.sound") }
                        .tint(Fleamark.moss)
                        .accessibilityIdentifier("settings.sound")
                } header: {
                    Text("settings.game")
                }

                Section {
                    if shop.isPro {
                        Label("settings.pro.owned", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Fleamark.moss)
                    } else {
                        Button {
                            dismiss()
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 350_000_000)
                                session.showPaywall = true
                            }
                        } label: {
                            Text("settings.pro.open")
                        }
                        .accessibilityIdentifier("settings.pro")
                    }
                    Button {
                        Task { await shop.restore() }
                    } label: {
                        Text("paywall.restore")
                    }
                    .disabled(shop.busy)
                    .accessibilityIdentifier("settings.restore")
                } header: {
                    Text("settings.pro")
                }

                HoardingPreference()

                Section {
                    Link(destination: LegalLinks.privacy) { Text("legal.privacy") }
                        .accessibilityIdentifier("settings.privacy")
                    Link(destination: LegalLinks.terms) { Text("legal.terms") }
                        .accessibilityIdentifier("settings.terms")
                    Link(destination: LegalLinks.eula) { Text("legal.eula") }
                        .accessibilityIdentifier("settings.eula")
                    Text("settings.font")
                        .font(.footnote)
                        .foregroundStyle(Fleamark.inkSoft)
                        .accessibilityIdentifier("settings.font")
                } header: {
                    Text("settings.legal")
                } footer: {
                    Text(verbatim: "Krempel \(Self.version)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Fleamark.paper)
            .navigationTitle(Text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("common.done")
                    }
                    .accessibilityIdentifier("settings.done")
                }
            }
            .alert(Text("purchase.note"), isPresented: Binding(get: { shop.note != nil },
                                                                set: { if !$0 { shop.note = nil } })) {
                Button("common.ok", role: .cancel) { shop.note = nil }
            } message: {
                Text(shop.note ?? "")
            }
        }
        .accessibilityIdentifier("settings.root")
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
