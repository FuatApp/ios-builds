import SwiftUI

/// Einstellungen: Pro, Format, Auflösung, Bildrate, Countdown, Ton, Werbung/ATT-Status, Rechtliches.
struct KnobsScreen: View {
    @Environment(Workbench.self) private var bench
    @Environment(AdLantern.self) private var lantern

    static let privacyURL = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/lumenspur/privacy.html")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    var body: some View {
        @Bindable var knobs = bench.knobs
        VStack(spacing: 0) {
            Form {
                Section {
                    if bench.pro {
                        Label("knobs.pro.owned", systemImage: "checkmark.seal.fill").foregroundStyle(Look.ember)
                    } else {
                        Button { bench.leaflet = .settings } label: {
                            Label("knobs.pro.get", systemImage: "sparkles")
                        }
                        .accessibilityIdentifier("knobs.pro")
                    }
                    Button { Task { await bench.keyring.recoverPurchase() } } label: { Text("knobs.pro.restore") }
                        .disabled(bench.keyring.busy)
                        .accessibilityIdentifier("knobs.restore")
                    if let message = bench.keyring.message {
                        Text(verbatim: message).font(.footnote).foregroundStyle(Look.paper)
                            .accessibilityIdentifier("knobs.message")
                    }
                } header: { Text("knobs.section.pro") }

                Section {
                    Picker(selection: Binding(get: { knobs.format }, set: { wanted in
                        if wanted == .heif10 && !AccessRules.heifOpen(pro: bench.pro) {
                            bench.leaflet = .heif
                        } else {
                            knobs.format = wanted
                        }
                    })) {
                        ForEach(StillFormat.allCases) { format in
                            Text(LocalizedStringKey(format.labelKey)).tag(format)
                        }
                    } label: { Text("knobs.format") }
                    Toggle(isOn: Binding(get: { knobs.wantsUHD && bench.pro }, set: { on in
                        if on && !bench.pro { bench.leaflet = .settings } else { knobs.wantsUHD = on }
                    })) { Text("knobs.uhd") }
                    Toggle(isOn: $knobs.sixtyFrames) { Text("knobs.sixty") }
                    Picker(selection: $knobs.countdown) {
                        ForEach(UserKnobs.countdownChoices, id: \.self) { value in
                            Text(value == 0 ? String(localized: "knobs.countdown.off") : "\(value) s").tag(value)
                        }
                    } label: { Text("knobs.countdown") }
                    Toggle(isOn: $knobs.shutterSound) { Text("knobs.sound") }
                } header: { Text("knobs.section.capture") }

                if lantern.hasAdSection {
                    Section {
                        HStack {
                            Text("knobs.ads.att")
                            Spacer()
                            Text(LocalizedStringKey(lantern.stance.labelKey)).foregroundStyle(Look.ash)
                                .accessibilityIdentifier("knobs.ads.stance")
                        }
                        Text("knobs.ads.explain").font(Look.caption).foregroundStyle(Look.ash)
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            Button { UIApplication.shared.open(url) } label: { Text("knobs.ads.openSettings") }
                        }
                    } header: { Text("knobs.section.ads") }
                }

                Section {
                    Link(destination: Self.privacyURL) { Text("knobs.privacy") }
                    Link(destination: Self.termsURL) { Text("knobs.terms") }
                    Text("knobs.offline").font(Look.caption).foregroundStyle(Look.ash)
                    HStack {
                        Text("knobs.version")
                        Spacer()
                        Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                            .foregroundStyle(Look.ash)
                    }
                } header: { Text("knobs.section.about") }
            }
            .scrollContentBackground(.hidden)
            LanternSlot(spot: .knobs)
        }
        .background(Look.night.ignoresSafeArea())
        .navigationTitle(Text("knobs.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            lantern.recheckStance()
            bench.keyring.forgetMessage()
        }
        .accessibilityIdentifier("knobs.root")
    }
}
