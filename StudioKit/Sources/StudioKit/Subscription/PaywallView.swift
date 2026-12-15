import SwiftUI
import StoreKit

/// 3.1.2-konforme Paywall „by construction":
/// zeigt Titel/Dauer/Preis exakt aus dem Store, Auto-Renew-Hinweis, Terms+Privacy, **Restore**.
/// Kein Trial-Toggle-Pattern (seit Anfang 2026 ein häufiger Ablehnungsgrund).
public struct PaywallView: View {
    @Environment(\.appConfig) private var config
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var selected: Product?
    @State private var selectedScreenshotOfferID: String?
    @State private var showRestoreFailed = false
    @State private var showPurchaseFailed = false

    /// Screenshot-CI-Lauf? Nur dann darf das statische `screenshotOffering`
    /// gerendert werden — im echten Betrieb kommen Angebote immer aus dem Store.
    private var isScreenshotRun: Bool {
        CommandLine.arguments.contains("-uiScreenshots")
    }

    private let onComplete: (() -> Void)?

    public init(onComplete: (() -> Void)? = nil) {
        self.onComplete = onComplete
    }

    public var body: some View {
        ZStack {
            background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: StudioSpacing.lg) {
                    // Nur Header + Benefit-Darstellung variieren pro Style (4.3(b)).
                    // Picker, Kauf-Button und Fineprint (3.1.2-Pflicht) sind IMMER identisch.
                    switch config.paywallStyle {
                    case .benefitList:
                        header
                        benefits
                    case .featureCards:
                        header
                        featureCards
                    case .heroGradient:
                        heroHeader
                        compactBenefits
                    case .comparison:
                        header
                        comparisonTable
                    }
                    packagePicker
                    purchaseButton
                    fineprint
                }
                .padding(StudioSpacing.lg)
                .padding(.bottom, StudioSpacing.xl)
            }
            closeButton
        }
        .task {
            if subs.products.isEmpty { await subs.refresh() }
            selected = defaultProduct
            // Screenshot-Angebot: letzter Eintrag vorausgewählt (Konvention: Jahres-Abo
            // ans Ende — spiegelt die Jahres-Präferenz von `defaultProduct`).
            if showsScreenshotOffering {
                selectedScreenshotOfferID = config.screenshotOffering.last?.id
            }
        }
        .alert("paywall.restore.failed.title", isPresented: $showRestoreFailed) {
            Button("common.ok", role: .cancel) {}
        } message: {
            Text("paywall.restore.failed.message")
        }
        .alert("paywall.purchase.failed.title", isPresented: $showPurchaseFailed) {
            Button("common.ok", role: .cancel) {}
        } message: {
            Text(subs.purchaseError ?? String(localized: "paywall.purchase.failed.message"))
        }
        .onChange(of: subs.isPro) { _, isPro in
            // Einzige Quelle für „erfolgreich → schließen" (Kauf UND Restore). Verhindert doppeltes dismiss.
            if isPro { onComplete?(); dismiss() }
        }
    }

    // MARK: Sections

    private var header: some View {
        VStack(spacing: StudioSpacing.sm) {
            Text(config.appName)
                .font(.studioLargeTitle)
            Text(config.tagline)
                .font(.studioBody)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, StudioSpacing.xxl)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.md) {
            ForEach(Array(config.paywallBenefits.enumerated()), id: \.offset) { _, benefit in
                Label {
                    Text(benefit).font(.studioBody)
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(config.accent)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Style .featureCards — Benefits als 2-Spalten-Karten-Grid

    private var featureCards: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: StudioSpacing.sm),
                GridItem(.flexible(), spacing: StudioSpacing.sm)
            ],
            spacing: StudioSpacing.sm
        ) {
            ForEach(Array(config.paywallBenefits.enumerated()), id: \.offset) { index, benefit in
                VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                    Image(systemName: benefitIcon(at: index))
                        .font(.title3)
                        .foregroundStyle(config.accent)
                    Text(benefit)
                        .font(.studioCaption)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(StudioSpacing.md)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                .background {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(Color.studioSecondaryBackground)
                }
            }
        }
    }

    /// Symbol für die Benefit-Karte an `index`; fehlt ein Eintrag → Häkchen als Fallback.
    private func benefitIcon(at index: Int) -> String {
        config.benefitIcons.indices.contains(index) ? config.benefitIcons[index] : "checkmark.circle.fill"
    }

    // MARK: Style .heroGradient — großer Gradient-Header, Benefits kompakt

    private var heroHeader: some View {
        VStack(spacing: StudioSpacing.md) {
            if config.paywallHeroImageAssets.isEmpty {
                Image(systemName: config.onboardingPages.first?.systemImage ?? "sparkles")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.white)
            } else {
                HStack(spacing: -StudioSpacing.sm) {
                    ForEach(config.paywallHeroImageAssets, id: \.self) { asset in
                        Image(asset)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 76)
                    }
                }
            }
            Text(config.appName)
                .font(.studioLargeTitle)
                .foregroundStyle(.white)
            Text(config.tagline)
                .font(.studioBody)
                .foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, StudioSpacing.lg)
        .padding(.vertical, StudioSpacing.xl)
        .background {
            RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous)
                .fill(LinearGradient(
                    colors: [config.accent, config.accentSecondary],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
        }
        .padding(.top, StudioSpacing.xxl)
    }

    private var compactBenefits: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            ForEach(Array(config.paywallBenefits.enumerated()), id: \.offset) { _, benefit in
                Label {
                    Text(benefit).font(.studioCaption)
                } icon: {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(config.accent)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Style .comparison — Free-vs-Pro-Tabelle

    private var comparisonTable: some View {
        VStack(spacing: 0) {
            HStack(spacing: StudioSpacing.sm) {
                Spacer()
                Text("paywall.comparison.free")
                    .font(.studioCaption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: comparisonColumnWidth)
                Text("paywall.comparison.pro")
                    .font(.studioCaption.weight(.bold))
                    .foregroundStyle(config.accent)
                    .frame(width: comparisonColumnWidth)
            }
            .padding(.vertical, StudioSpacing.sm)

            // Gratis enthaltene Leistungen: Häkchen in beiden Spalten.
            ForEach(Array(config.freeTierLabels.enumerated()), id: \.offset) { _, label in
                // Key erst als String materialisieren (Konvention: keine Literal-Interpolation).
                comparisonRow(text: Text(LocalizedStringKey(label)), includedInFree: true)
            }
            // Pro-Benefits: Strich in der Free-Spalte, Häkchen in der Pro-Spalte.
            ForEach(Array(config.paywallBenefits.enumerated()), id: \.offset) { _, benefit in
                comparisonRow(text: Text(benefit), includedInFree: false)
            }
        }
        .padding(.horizontal, StudioSpacing.md)
        .padding(.bottom, StudioSpacing.sm)
        .background {
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(Color.studioSecondaryBackground)
        }
    }

    private var comparisonColumnWidth: CGFloat { 44 }

    private func comparisonRow(text: Text, includedInFree: Bool) -> some View {
        HStack(spacing: StudioSpacing.sm) {
            text
                .font(.studioCaption)
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if includedInFree {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.secondary)
                } else {
                    Image(systemName: "minus")
                        .foregroundStyle(Color.secondary.opacity(0.5))
                }
            }
            .frame(width: comparisonColumnWidth)
            Image(systemName: "checkmark")
                .foregroundStyle(config.accent)
                .frame(width: comparisonColumnWidth)
        }
        .font(.caption.weight(.semibold))
        .padding(.vertical, StudioSpacing.sm)
    }

    private var packagePicker: some View {
        VStack(spacing: StudioSpacing.sm) {
            if isScreenshotRun, !config.screenshotOffering.isEmpty {
                // Screenshot-CI: IMMER das statische Anzeige-Angebot — es hat Vorrang vor
                // echten StoreKit-Produkten, denn der Simulator haengt am US-Storefront
                // und wuerde $-Preise und englische Produktnamen in die de-DE-Screenshots
                // rendern (traf alle Apps bis 2026-07-14). displayPrice liefert je Sprache
                // den richtigen Preis (localizedPrices).
                ForEach(config.screenshotOffering) { offer in
                    screenshotOfferRow(offer)
                }
            } else if !subs.products.isEmpty {
                ForEach(subs.products, id: \.id) { product in
                    productRow(product)
                }
            } else if subs.isLoadingOffering {
                ProgressView().padding()
            } else {
                // Laden fehlgeschlagen oder keine Produkte → KEIN ewiger Spinner, sondern Hinweis + Retry.
                // (App-Review lehnt eine endlos ladende Paywall sonst unter 2.1 ab.)
                VStack(spacing: StudioSpacing.sm) {
                    Text("paywall.load.failed")
                        .font(.studioBody)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("paywall.retry") {
                        Task { await subs.refresh(); selected = defaultProduct }
                    }
                    .font(.studioHeadline)
                    .tint(config.accent)
                }
                .padding()
            }
        }
    }

    private func productRow(_ product: Product) -> some View {
        let isSelected = selected?.id == product.id
        return Button {
            selected = product
            Haptics.selection()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    // Titel + Dauer exakt aus dem Store (Pflicht 3.1.2).
                    Text(product.displayName)
                        .font(.studioHeadline)
                    Text(durationText(for: product))
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    // Einführungsangebot (z.B. „7 Tage gratis") nur ausweisen, wenn der Nutzer
                    // tatsächlich Anspruch darauf hat (3.1.2 — nicht irreführend).
                    if let intro = introText(for: product) {
                        Text(intro)
                            .font(.studioCaption.weight(.semibold))
                            .foregroundStyle(config.accent)
                    }
                }
                Spacer()
                // Preis exakt aus dem Store (Pflicht 3.1.2).
                Text(product.displayPrice)
                    .font(.studioHeadline)
            }
            .padding(StudioSpacing.md)
            .background {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .stroke(isSelected ? config.accent : Color.secondary.opacity(0.3),
                            lineWidth: isSelected ? 2 : 1)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .fill(isSelected ? config.accent.opacity(0.08) : .clear)
                    )
            }
        }
        .buttonStyle(.plain)
    }

    /// Anzeige-Zeile des Screenshot-Angebots — gleiche Optik wie `productRow`.
    private func screenshotOfferRow(_ offer: ScreenshotOffer) -> some View {
        let isSelected = selectedScreenshotOfferID == offer.id
        return Button {
            selectedScreenshotOfferID = offer.id
            Haptics.selection()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.name)
                        .font(.studioHeadline)
                    Text(offer.period)
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    if let intro = offer.intro {
                        Text(intro)
                            .font(.studioCaption.weight(.semibold))
                            .foregroundStyle(config.accent)
                    }
                }
                Spacer()
                Text(offer.displayPrice)
                    .font(.studioHeadline)
            }
            .padding(StudioSpacing.md)
            .background {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .stroke(isSelected ? config.accent : Color.secondary.opacity(0.3),
                            lineWidth: isSelected ? 2 : 1)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .fill(isSelected ? config.accent.opacity(0.08) : .clear)
                    )
            }
        }
        .buttonStyle(.plain)
    }

    private var purchaseButton: some View {
        Button {
            Task {
                guard let product = selected else { return }
                let success = await subs.purchase(product)
                // Erfolg → schließt via .onChange(isPro). Fehler (kein Abbruch) → Alert zeigen.
                if !success, subs.purchaseError != nil { showPurchaseFailed = true }
            }
        } label: {
            if subs.isLoading {
                ProgressView().tint(.white)
            } else {
                Text("paywall.cta")
            }
        }
        .buttonStyle(.studio)
        // Im Screenshot-Lauf bleibt der CTA sichtbar/aktiv gerendert (kein echter Kauf möglich).
        .disabled((selected == nil && !showsScreenshotOffering) || subs.isLoading)
    }

    private var showsScreenshotOffering: Bool {
        isScreenshotRun && subs.products.isEmpty && !config.screenshotOffering.isEmpty
    }

    private var fineprint: some View {
        VStack(spacing: StudioSpacing.sm) {
            // Auto-Renew-Hinweis (Pflicht 3.1.2).
            Text("paywall.autorenew.disclosure")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: StudioSpacing.md) {
                Button("paywall.restore") { Task { await restore() } }
                Text("•").foregroundStyle(.secondary)
                Button("paywall.terms") { openURL(config.termsURL) }
                Text("•").foregroundStyle(.secondary)
                Button("paywall.privacy") { openURL(config.privacyURL) }
            }
            .font(.caption)
            .tint(.secondary)
        }
    }

    private var closeButton: some View {
        VStack {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(StudioSpacing.sm)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityIdentifier("paywall.close")
                .padding()
            }
            Spacer()
        }
    }

    private var background: some View {
        LinearGradient(
            colors: [config.accent.opacity(0.15), config.accentSecondary.opacity(0.05), .clear],
            startPoint: .top, endPoint: .center
        )
    }

    // MARK: Helpers

    private var defaultProduct: Product? {
        // Bevorzugt Jahres-Abo (bester perceived value), sonst Monats-, sonst erstes.
        let products = subs.products
        return products.first { $0.subscription?.subscriptionPeriod.unit == .year }
            ?? products.first { $0.subscription?.subscriptionPeriod.unit == .month }
            ?? products.first
    }

    private func durationText(for product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else {
            return String(localized: "paywall.duration.oneTime")
        }
        return period.localizedDescription
    }

    /// Liefert z.B. „7 Tage gratis", wenn das Produkt einen kostenlosen Trial hat UND der
    /// Nutzer dafür berechtigt ist.
    private func introText(for product: Product) -> String? {
        guard subs.introEligibleProductIDs.contains(product.id),
              let intro = product.subscription?.introductoryOffer,
              intro.paymentMode == .freeTrial else { return nil }
        return String(localized: "paywall.intro.freeTrial \(intro.period.localizedLength)")
    }

    private func restore() async {
        let success = await subs.restore()
        // Erfolg → schließt via .onChange(isPro) (gleicher Pfad wie Kauf, kein doppeltes dismiss).
        if !success { showRestoreFailed = true }
    }
}

// MARK: - Subscription Period → lesbare Dauer

extension Product.SubscriptionPeriod {
    var localizedDescription: String {
        let plural = value > 1
        switch unit {
        case .day:   return plural ? String(localized: "period.days \(value)")   : String(localized: "period.day")
        case .week:  return plural ? String(localized: "period.weeks \(value)")  : String(localized: "period.week")
        case .month: return plural ? String(localized: "period.months \(value)") : String(localized: "period.month")
        case .year:  return plural ? String(localized: "period.years \(value)")  : String(localized: "period.year")
        @unknown default: return ""
        }
    }

    /// Reine Längenangabe, z.B. „7 Tage" / „1 Woche" (für Trial-Texte).
    var localizedLength: String {
        let plural = value > 1
        switch unit {
        case .day:   return plural ? String(localized: "length.days \(value)")   : String(localized: "length.day")
        case .week:  return plural ? String(localized: "length.weeks \(value)")  : String(localized: "length.week")
        case .month: return plural ? String(localized: "length.months \(value)") : String(localized: "length.month")
        case .year:  return plural ? String(localized: "length.years \(value)")  : String(localized: "length.year")
        @unknown default: return ""
        }
    }
}
