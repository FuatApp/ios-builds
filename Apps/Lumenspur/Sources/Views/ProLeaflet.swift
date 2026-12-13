import SwiftUI

/// Pro-Seite: eigene Beispielbilder, was Pro freischaltet, Preis vom Store, Einmalkauf, Wiederherstellen,
/// Nutzungsbedingungen und Datenschutz. Für Import und langen Clip zusätzlich ein freiwilliges
/// Werbevideo als Probe.
struct ProLeaflet: View {
    let reason: LeafletReason
    @Environment(Workbench.self) private var bench
    @Environment(AdLantern.self) private var lantern
    @Environment(\.dismiss) private var dismiss

    private let perks = ["leaflet.perk.modes", "leaflet.perk.unlimited", "leaflet.perk.import",
                         "leaflet.perk.movie", "leaflet.perk.heif", "leaflet.perk.noAds"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 36, height: 36)
                    }
                    .foregroundStyle(Look.ash)
                    .accessibilityLabel(Text("leaflet.close"))
                    .accessibilityIdentifier("leaflet.close")
                }
                examples
                Text(LocalizedStringKey(reason.headlineKey))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Look.paper)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(perks, id: \.self) { key in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Look.ember)
                            Text(LocalizedStringKey(key)).foregroundStyle(Look.paper)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                priceBlock
                if reason.allowsVoucher && lantern.offersRewarded && !bench.pro {
                    Button { bench.earnVoucher() } label: {
                        Label("leaflet.voucher", systemImage: "play.rectangle")
                    }
                    .buttonStyle(HairlinePressStyle())
                    .accessibilityIdentifier("leaflet.voucher")
                }
                legal
            }
            .padding(20)
            .frame(maxWidth: Look.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Look.night.ignoresSafeArea())
        .task {
            bench.keyring.forgetMessage()
            await bench.keyring.fetchOffer()
            lantern.refreshReadiness()
        }
        .onChange(of: bench.pro) { _, owned in if owned { dismiss() } }
        .accessibilityIdentifier("leaflet.root")
    }

    private var examples: some View {
        HStack(spacing: 8) {
            ForEach([ShotMode.lightPaint, .trails, .sparks], id: \.self) { mode in
                ZStack {
                    Color.black
                    if let picture = bench.demos.picture(for: mode) {
                        Image(uiImage: picture).resizable().scaledToFill()
                    }
                }
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }

    private var priceBlock: some View {
        VStack(spacing: 10) {
            if bench.keyring.phase == .unavailable {
                Text("leaflet.storeMissing").font(.callout).foregroundStyle(Look.paper)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button { Task { await bench.keyring.fetchOffer() } } label: {
                    Label("leaflet.reload", systemImage: "arrow.clockwise")
                }
                .buttonStyle(HairlinePressStyle())
                .accessibilityIdentifier("leaflet.reload")
            } else {
                Button { Task { await bench.keyring.buy() } } label: {
                    if let price = bench.keyring.priceLabel, !bench.keyring.busy {
                        Text(String(format: String(localized: "leaflet.buy"), price))
                    } else {
                        ProgressView().tint(Look.night)
                    }
                }
                .buttonStyle(GlowPressStyle())
                .disabled(!(bench.keyring.canBuy || bench.boot.scripted))
                .accessibilityIdentifier("leaflet.buy")
            }
            Text("leaflet.once").font(Look.caption).foregroundStyle(Look.ash)
                .accessibilityIdentifier("leaflet.once")
            if let message = bench.keyring.message {
                Text(verbatim: message).font(.footnote).foregroundStyle(Look.paper)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("leaflet.message")
            }
            Button { Task { await bench.keyring.recoverPurchase() } } label: { Text("leaflet.restore") }
                .font(.subheadline)
                .foregroundStyle(Look.paper)
                .disabled(bench.keyring.busy)
                .accessibilityIdentifier("leaflet.restore")
        }
    }

    private var legal: some View {
        HStack(spacing: 18) {
            Link(destination: KnobsScreen.termsURL) { Text("knobs.terms") }
            Link(destination: KnobsScreen.privacyURL) { Text("knobs.privacy") }
        }
        .font(.footnote)
        .foregroundStyle(Look.ash)
        .frame(maxWidth: .infinity)
    }
}
