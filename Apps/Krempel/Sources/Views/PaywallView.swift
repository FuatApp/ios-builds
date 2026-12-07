import SwiftUI
import KrempelCore

/// Rechtliche Links (Live-Seiten unter web/public/krempel, gehostet auf GitHub Pages).
enum LegalLinks {
    static let privacy = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/krempel/privacy.html")!
    static let terms = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/krempel/terms.html")!
    /// Apples Standard-EULA (3.1.2: Nutzungsbedingungen-Link vor dem Kauf).
    static let eula = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

/// Krempel Pro: Einmalkauf, Preis aus StoreKit, Wiederherstellen, EULA/Datenschutz. Keine Werbung hier.
/// Gleiche Pixel-Welt wie das Spiel, kein Verlauf-Glas-Look.
struct PaywallView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var shop: ProShop
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            PaperBackground()
            VStack(spacing: 0) {
                AwningStripe()
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.title3.weight(.bold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("common.close"))
                    .accessibilityIdentifier("paywall.close")
                }
                .padding(.horizontal, 8)
                ScrollView {
                    VStack(spacing: 18) {
                        HStack(spacing: -8) {
                            PixelArt(ArtName.merchant("kalle"), size: 72, tint: Fleamark.slate, letter: "K")
                            PixelArt(ArtName.merchant("hilde"), size: 88, tint: Fleamark.awning, letter: "H")
                            PixelArt(ArtName.merchant("mira"), size: 72, tint: Fleamark.moss, letter: "M")
                        }
                        Text("paywall.title")
                            .font(Fleamark.pixel(34, relativeTo: .largeTitle))
                            .multilineTextAlignment(.center)
                        Text("paywall.subtitle")
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        benefits
                        priceBlock
                        legal
                    }
                    .padding(20)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(Fleamark.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall.root")
        .task { await shop.load() }
        .onChange(of: shop.isPro) { _, pro in
            if pro { dismiss() }
        }
        .alert(Text("purchase.note"), isPresented: Binding(get: { shop.note != nil },
                                                            set: { if !$0 { shop.note = nil } })) {
            Button("common.ok", role: .cancel) { shop.note = nil }
        } message: {
            Text(shop.note ?? "")
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 10) {
            benefit("paywall.benefit.acts")
            benefit("paywall.benefit.endless")
            benefit("paywall.benefit.daily")
            benefit("paywall.benefit.content")
            benefit("paywall.benefit.noads")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plank()
    }

    private func benefit(_ key: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PixelArt("ui-stamp", size: 22, tint: Fleamark.moss, letter: "✓")
            Text(key)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var priceBlock: some View {
        VStack(spacing: 10) {
            if shop.isPro {
                Text("paywall.owned")
                    .font(.headline)
                    .foregroundStyle(Fleamark.moss)
            } else {
                if let price = shop.displayPrice {
                    // Systemschrift: Pixelify Sans verformt Währungszeichen (€).
                    Text(price)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .accessibilityIdentifier("paywall.price")
                    Text("paywall.once")
                        .font(.headline)
                } else if shop.loadState == .failed {
                    Text("paywall.unavailable")
                        .font(.body)
                        .multilineTextAlignment(.center)
                } else {
                    ProgressView()
                }
                Button {
                    Task { await shop.purchase() }
                } label: {
                    if let price = shop.displayPrice {
                        Text(String(format: String(localized: "paywall.buy"), price))
                    } else {
                        Text("paywall.buy.plain")
                    }
                }
                .buttonStyle(.signMoss)
                .disabled(!shop.canPurchase)
                .accessibilityIdentifier("paywall.buy")
            }
            Button {
                Task { await shop.restore() }
            } label: {
                Text("paywall.restore")
            }
            .buttonStyle(.signQuiet)
            .disabled(shop.busy)
            .accessibilityIdentifier("paywall.restore")
        }
    }

    private var legal: some View {
        VStack(spacing: 6) {
            Text("paywall.legal")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                Link(destination: LegalLinks.eula) {
                    Text("legal.eula").underline()
                }
                .accessibilityIdentifier("paywall.eula")
                Link(destination: LegalLinks.privacy) {
                    Text("legal.privacy").underline()
                }
                .accessibilityIdentifier("paywall.privacy")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Fleamark.awning)
        }
    }
}
