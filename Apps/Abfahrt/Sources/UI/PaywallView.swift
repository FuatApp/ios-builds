import SwiftUI

/// Paywall: Nutzen zuerst („Werbefrei" ganz oben), jede Pro-Funktion als echte Vorschau.
/// Kaufleiste unten fest: Jahr (vorgewählt) / Monat / Lifetime, Preis + Laufzeit +
/// Verlängerungshinweis direkt über dem Knopf (Guideline 3.1.2), Preise nur aus StoreKit.
/// Kein Probeabo, kein Countdown, kein Druck, jederzeit schließbar.
struct PaywallView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScreenFrame(id: "screen.paywall") {
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        intro
                        widgetPreviews
                        liveActivityPreview
                        photoPreview
                        soundPreview
                        weekPreview
                        WeatherAttributionView()
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                purchaseBar
            }
        }
        .task { await pro.start() }
        .onDisappear { pro.message = nil }
        .onChange(of: pro.isPro) { _, owned in
            if owned { model.reload() }
        }
    }

    // MARK: Kopf

    private var topBar: some View {
        HStack {
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 36, height: 36)
                    .overlay(Circle().strokeBorder(Palette.scaleOff, lineWidth: 1))
            }
            .accessibilityLabel(Text("common.close"))
            .accessibilityIdentifier("paywall.close")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("paywall.title")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(Palette.ink)
            Text("paywall.subtitle")
                .font(.title3)
                .foregroundStyle(Palette.amber)
            benefits
                .padding(.top, 4)
            Text("paywall.body")
                .font(.subheadline)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
            ScaleTicks(count: 61, majorEvery: 10, lit: pro.isPro ? 1 : 0.5, height: 10)
                .padding(.top, 6)
        }
    }

    /// Reihenfolge ist Absicht: „Werbefrei" steht ganz oben.
    private static let benefitKeys = [
        "paywall.benefit.adfree",
        "paywall.benefit.widgets",
        "paywall.benefit.studio",
        "paywall.benefit.live",
        "paywall.benefit.more",
    ]

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Self.benefitKeys, id: \.self) { key in
                HStack(alignment: .center, spacing: 10) {
                    // Skalenstrich statt Häkchen-Emoji: eigene Instrumenten-Sprache.
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Palette.amber)
                        .frame(width: 12, height: 3)
                    Text(L(key))
                        .font(.body.weight(key == "paywall.benefit.adfree" ? .semibold : .regular))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(key)
            }
        }
    }

    // MARK: Vorschauen

    private var weather: WeatherSnapshot { model.weather ?? DemoData.sampleWeather(now: model.now) }
    private var countdown: Countdown { model.countdown ?? DemoData.sampleCountdown(now: model.now) }
    private var usesSamples: Bool { model.weather == nil || model.countdown == nil }

    private var widgetPreviews: some View {
        InstrumentSection(title: L("paywall.feature.widgets")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    TripsTile(summary: model.tripLog.summary(for: model.now, now: model.now))
                    WeatherTile(weather: weather, now: model.now)
                    CountdownTile(countdown: countdown, now: model.now)
                }
            }
            Text(usesSamples ? L("paywall.feature.widgets.sample") : L("paywall.feature.widgets.text"))
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
        }
    }

    private var liveActivityPreview: some View {
        InstrumentSection(title: L("paywall.feature.live")) {
            HStack(spacing: 14) {
                Image(systemName: "car.fill")
                    .font(.title2)
                    .foregroundStyle(Palette.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("paywall.live.running")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.inkDim)
                    Text(verbatim: "0:18:42")
                        .font(.system(size: 28, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Label(Fmt.temperature(weather.temperatureCelsius), systemImage: weather.symbolName)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text(LF("paywall.live.countdown", countdown.title, max(0, countdown.daysLeft(from: model.now))))
                        .font(.caption)
                        .foregroundStyle(Palette.amber)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.scaleOff.opacity(0.5), lineWidth: 0.5))
            Text("paywall.feature.live.text")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var photoPreview: some View {
        InstrumentSection(title: L("paywall.feature.photos")) {
            HStack(spacing: 14) {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Palette.panelRaised)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(i == 2 ? Palette.amber : Palette.scaleOff, lineWidth: 1))
                            .overlay(Image(systemName: "photo").foregroundStyle(i == 2 ? Palette.amber : Palette.scaleOff))
                            .frame(width: 74, height: 74)
                            .offset(x: CGFloat(i) * 14, y: CGFloat(2 - i) * 8)
                    }
                }
                .frame(width: 110, height: 96)
                Text(LF("paywall.feature.photos.text", PhotoFiles.proLimit))
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var soundPreview: some View {
        InstrumentSection(title: L("paywall.feature.sounds")) {
            HStack(spacing: 10) {
                ForEach(SoundSet.allCases, id: \.self) { set in
                    Button {
                        SoundPlayer.shared.preview(set.greetingFile)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "play.fill").foregroundStyle(Palette.amber)
                            Text(L("sound.\(set.rawValue)"))
                                .font(.caption2)
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .raisedPlate()
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("paywall.feature.sounds.text")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
        }
    }

    private var weekPreview: some View {
        let week = model.tripLog.week(endingOn: model.now)
        let maxMinutes = max(1, week.map { $0.summary.duration }.max() ?? 1)
        return InstrumentSection(title: L("paywall.feature.week")) {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(week.enumerated()), id: \.offset) { _, entry in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Palette.amber)
                            .frame(height: max(3, CGFloat(entry.summary.duration / maxMinutes) * 70))
                        Text(entry.day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2)
                            .foregroundStyle(Palette.inkDim)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)
            Text("paywall.feature.week.text")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
        }
    }

    // MARK: Kauf

    /// Feste Leiste unter der Scrollfläche: alles, was 3.1.2 verlangt, ist ohne Scrollen sichtbar.
    /// Schriftgröße gedeckelt (bis xxxLarge ≈ 1,35×), damit sie auch auf dem iPhone SE passt.
    private var purchaseBar: some View {
        VStack(spacing: 10) {
            if let message = pro.message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Palette.amber)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture { pro.message = nil }
            }

            if pro.isPro {
                Text(ownedText)
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("paywall.ownedPlan")
            } else if pro.productsFailed {
                loadFailed
            } else if pro.isLoadingProducts {
                ProgressView()
                    .tint(Palette.amber)
                    .frame(minHeight: 70)
                    .accessibilityIdentifier("paywall.loadingPlans")
            } else {
                Text("paywall.honest")
                    .font(.caption2)
                    .foregroundStyle(Palette.inkDim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("paywall.honest")
                planPicker
                if let offer = pro.selectedOffer {
                    Text(termsText(offer))
                        .font(.caption)
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("paywall.termsLine")
                }
            }

            Button {
                Task { await pro.purchase() }
            } label: {
                if pro.isPro {
                    Text("paywall.owned")
                } else if pro.activity == .purchasing {
                    ProgressView().tint(Palette.panel)
                } else if pro.productsFailed {
                    Text("paywall.unavailable")
                } else if pro.selectedOffer == nil {
                    Text("paywall.loading")
                } else {
                    Text(L("paywall.buy.\(pro.selectedPlan.rawValue)"))
                }
            }
            .buttonStyle(AmberButtonStyle())
            // Ohne geladenes Produkt wird nie gekauft und nie freigeschaltet.
            .disabled(pro.isPro || pro.activity != nil || pro.selectedOffer == nil)
            .accessibilityIdentifier("paywall.buy")

            footerLinks
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(Palette.panel)
        .overlay(alignment: .top) { Rectangle().fill(Palette.scaleOff.opacity(0.5)).frame(height: 0.5) }
    }

    private var ownedText: String {
        switch pro.activePlan {
        case .lifetime: return L("paywall.owned.lifetime")
        case .yearly, .monthly: return L("paywall.owned.subscription")
        case nil: return L("paywall.owned")
        }
    }

    private var loadFailed: some View {
        VStack(spacing: 8) {
            Text("paywall.loadFailed")
                .font(.caption)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await pro.loadProducts() }
            } label: {
                Label(L("paywall.reload"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .accessibilityIdentifier("paywall.reload")
        }
    }

    private var planPicker: some View {
        HStack(spacing: 8) {
            ForEach(ProPlan.allCases) { plan in
                if let offer = pro.offers[plan] {
                    planCard(offer)
                }
            }
        }
        .padding(.top, 8) // Platz für das Ersparnis-Schild
    }

    private func planCard(_ offer: PlanOffer) -> some View {
        let selected = pro.selectedPlan == offer.plan
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            pro.selectedPlan = offer.plan
        } label: {
            VStack(spacing: 3) {
                Text(L("paywall.plan.\(offer.plan.rawValue)"))
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(selected ? Palette.amber : Palette.inkDim)
                Text(verbatim: offer.displayPrice)
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                Text(periodText(offer))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Palette.inkDim)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 70)
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .background(selected ? Palette.panelRaised : Color.clear, in: shape)
            .overlay(shape.strokeBorder(selected ? Palette.amber : Palette.scaleOff, lineWidth: selected ? 1.5 : 1))
            .overlay(alignment: .top) {
                // Jahr und Lifetime tragen beide ein Schild: gleich sichtbar, Jahr bleibt vorgewählt.
                if let badge = badgeText(offer) {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(Palette.panel)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Palette.amber, in: Capsule())
                        .offset(y: -9)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityIdentifier("paywall.plan.\(offer.plan.rawValue)")
    }

    private func badgeText(_ offer: PlanOffer) -> String? {
        switch offer.plan {
        case .yearly: return pro.yearlySavingsPercent.map { LF("paywall.plan.save", $0) }
        case .lifetime: return L("paywall.plan.lifetime.badge")
        case .monthly: return nil
        }
    }

    private func periodText(_ offer: PlanOffer) -> String {
        switch offer.plan {
        case .yearly:
            if let perMonth = offer.perMonthText { return LF("paywall.period.yearly.perMonth", perMonth) }
            return L("paywall.period.yearly")
        case .monthly:
            return L("paywall.period.monthly")
        case .lifetime:
            return L("paywall.period.lifetime")
        }
    }

    /// Preis + Laufzeit + „verlängert sich automatisch, in den Einstellungen kündbar".
    private func termsText(_ offer: PlanOffer) -> String {
        LF("paywall.terms.\(offer.plan.rawValue)", offer.displayPrice)
    }

    private var footerLinks: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { footerLinkItems }
            VStack(spacing: 6) { footerLinkItems }
        }
        .font(.caption)
        .lineLimit(1)
        .foregroundStyle(Palette.inkDim)
    }

    @ViewBuilder
    private var footerLinkItems: some View {
        Button {
            Task { await pro.restore() }
        } label: {
            Text(pro.activity == .restoring ? L("paywall.restoring") : L("paywall.restore"))
        }
        .disabled(pro.activity != nil)
        .accessibilityIdentifier("paywall.restore")
        Link(destination: LegalLinks.eula) { Text("paywall.eula") }
            .accessibilityIdentifier("paywall.eula")
        Link(destination: LegalLinks.privacy) { Text("paywall.privacy") }
            .accessibilityIdentifier("paywall.privacy")
    }
}
