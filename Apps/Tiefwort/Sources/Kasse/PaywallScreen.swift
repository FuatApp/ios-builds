import SwiftUI
import LotCore

/// Links der Pflichtangaben (3.1.2).
enum ShoreLinks {
    /// Eigener Lizenzvertrag (in App Store Connect hinterlegt): nimmt die CC-BY-SA-Wortdaten ausdrücklich aus.
    static let eula = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/tiefwort/terms.html")
    static let privacy = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/tiefwort/privacy.html")
    /// Dieselben Lexikon-Dateien wie in der App, unverschlüsselt (CC BY-SA 4.0, Abschnitt 3(b)(3)).
    static let wordData = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/tiefwort/lexicon/index.html")
    static let support = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/tiefwort/index.html")
}

/// „Dein Lernplan“: die eigene Rechnung, darunter Jahresabo (vorausgewählt) und Lifetime.
/// Schließen-Kreuz sofort sichtbar, kein Countdown, keine Rabatt-Tricks.
struct PaywallScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @Environment(\.dismiss) private var closeSheet
    let door: ProDoor
    @Environment(\.horizontalSizeClass) private var sheetWidth
    @State private var choice = Kasse.yearly

    private static let perks = ["kasse.perk.ads", "kasse.perk.count", "kasse.perk.reviews", "kasse.perk.worlds",
                                "kasse.perk.precise", "kasse.perk.history", "kasse.perk.bookmarks"]

    var body: some View {
        ChartPage {
            VStack(spacing: 0) {
                HStack {
                    LegendCaption(text: Lingo.t(door == .plan ? "kasse.caption.plan" : "kasse.caption"))
                    Spacer()
                    Button {
                        closeSheet()
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Lingo.t("common.close"))
                    .accessibilityIdentifier("offer.close")
                }
                .padding(.leading, 24)
                .padding(.trailing, 8)
                ScrollView {
                    ReadingColumn(width: 560) {
                        VStack(alignment: .leading, spacing: 0) {
                            reckoning
                            plans
                            perkList
                        }
                        .padding(.vertical, sheetWidth == .regular ? 28 : 0)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                    }
                }
                checkout
            }
        }
        .onAppear { kasse.outcome = .none }
        .task {
            if kasse.displayPrice(Kasse.yearly) == nil || kasse.displayPrice(Kasse.lifetime) == nil { await kasse.fetch() }
        }
        .onChange(of: kasse.isPro) { _, isPro in
            if isPro { closeSheet() }
        }
    }

    // MARK: Rechnung mit den eigenen Zahlen

    private var pace: PaceSum? {
        guard let world = logbook.world else { return nil }
        return logbook.pace(in: world)
    }

    private var reckoning: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let pace, pace.ahead > 0 {
                Text(Lingo.f("kasse.ahead", Lingo.count(pace.roundedAhead)))
                    .font(Letter.display(28))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("offer.ahead")
                paceRow(label: Lingo.t("kasse.pace.one"), value: duration(days: pace.daysAtOne), strong: false)
                paceRow(label: Lingo.t("kasse.pace.three"), value: duration(days: pace.daysAtThree), strong: true)
            } else {
                Text(Lingo.t("kasse.title"))
                    .font(Letter.display(30))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 8)
    }

    private func paceRow(label: String, value: String, strong: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(Letter.serif(16))
            Spacer(minLength: 12)
            Text(value)
                .font(Letter.sounding(16, weight: strong ? .bold : .regular))
                .foregroundStyle(strong ? ChartHue.deep : ChartHue.ink)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Hairline() }
    }

    /// „8,5 Jahre“ / „10 Monate“ / „3 Wochen“.
    private func duration(days: Int) -> String {
        if days >= 365 * 2 {
            let years = (Double(days) / 365.25 * 10).rounded() / 10
            return Lingo.f("kasse.years", years.formatted(.number.precision(.fractionLength(0...1))))
        }
        if days >= 60 {
            return Lingo.f("kasse.months", Int((Double(days) / 30.44).rounded()))
        }
        if days >= 14 {
            return Lingo.f("kasse.weeks", Int((Double(days) / 7).rounded()))
        }
        return Lingo.f("kasse.days", max(1, days))
    }

    private var perkList: some View {
        VStack(alignment: .leading, spacing: 7) {
            LegendCaption(text: Lingo.t("kasse.perks.caption"))
                .padding(.bottom, 2)
            ForEach(PaywallScreen.perks, id: \.self) { key in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "—").foregroundStyle(ChartHue.pencil)
                    Text(Lingo.t(key)).font(Letter.serif(16)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 22)
    }

    // MARK: Angebote

    private var plans: some View {
        VStack(spacing: 10) {
            planRow(id: Kasse.yearly,
                    title: Lingo.t("kasse.year.title"),
                    price: kasse.displayPrice(Kasse.yearly).map { Lingo.f("kasse.year.price", $0) },
                    note: kasse.monthlyShare().map { Lingo.f("kasse.year.month", $0) },
                    badge: kasse.trialOffered ? Lingo.t("kasse.trial.badge") : nil,
                    tag: "offer.year")
            planRow(id: Kasse.lifetime,
                    title: Lingo.t("kasse.life.title"),
                    price: kasse.displayPrice(Kasse.lifetime),
                    note: Lingo.t("kasse.life.note"),
                    badge: nil,
                    tag: "offer.life")
        }
        .padding(.top, 24)
    }

    private func planRow(id: String, title: String, price: String?, note: String?, badge: String?, tag: String) -> some View {
        let chosen = choice == id
        return Button {
            choice = id
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(chosen ? "●" : "○")
                    .font(Letter.sounding(16))
                    .foregroundStyle(chosen ? ChartHue.pencil : ChartHue.faint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Letter.serifStrong(19))
                    if let badge {
                        Text(badge.uppercased())
                            .font(Letter.caps(10))
                            .tracking(1)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .foregroundStyle(ChartHue.water)
                            .background(ChartHue.pencil)
                    }
                    if let note { Text(note).font(Letter.serif(14)).foregroundStyle(ChartHue.faint) }
                }
                Spacer(minLength: 8)
                Text(verbatim: price ?? "—")
                    .font(Letter.sounding(15, weight: .semibold))
                    .multilineTextAlignment(.trailing)
            }
            .padding(14)
            .background(chosen ? ChartHue.leaf : Color.clear)
            .overlay(Rectangle().stroke(chosen ? ChartHue.deep : ChartHue.hairline, lineWidth: chosen ? 1.6 : 0.8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(tag)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: Kaufleiste (immer sichtbar)

    private var checkout: some View {
        VStack(spacing: 8) {
            Hairline()
            Button {
                Task {
                    if chosenPrice == nil { await kasse.fetch() } else { await kasse.purchase(choice) }
                }
            } label: {
                if kasse.working || waitingForPrice {
                    ProgressView().tint(ChartHue.water)
                } else {
                    Text(chosenPrice == nil ? Lingo.t("kasse.price.retry") : buyTitle)
                }
            }
            .buttonStyle(StampButton())
            .disabled(kasse.working || waitingForPrice)
            .accessibilityIdentifier("offer.buy")
            Text(termsLine)
                .font(Letter.serif(11.5))
                .foregroundStyle(ChartHue.faint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("offer.terms.text")
            if let message = outcomeText {
                Text(message).font(Letter.serifItalic(13)).foregroundStyle(ChartHue.pencil)
            }
            HStack(spacing: 14) {
                Button(Lingo.t("kasse.restore")) { Task { await kasse.reclaim() } }
                    .accessibilityIdentifier("offer.restore")
                if let eula = ShoreLinks.eula {
                    Link(Lingo.t("kasse.terms"), destination: eula)
                        .accessibilityIdentifier("offer.eula")
                }
                if let privacy = ShoreLinks.privacy {
                    Link(Lingo.t("kasse.privacy"), destination: privacy)
                        .accessibilityIdentifier("offer.privacy")
                }
            }
            .font(Letter.serif(12))
            .foregroundStyle(ChartHue.deep)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(ChartHue.water)
    }

    private var chosenPrice: String? { kasse.displayPrice(choice) }
    private var waitingForPrice: Bool { chosenPrice == nil && (kasse.shelfState == .loading || kasse.shelfState == .idle) }

    private var buyTitle: String {
        if choice == Kasse.lifetime {
            return Lingo.f("kasse.buy.life", chosenPrice ?? "")
        }
        return kasse.trialOffered ? Lingo.t("kasse.buy.trial") : Lingo.t("kasse.buy.year")
    }

    private var termsLine: String {
        guard let price = chosenPrice else {
            return Lingo.t(waitingForPrice ? "kasse.price.loading" : "kasse.price.failed")
        }
        if choice == Kasse.lifetime { return Lingo.t("kasse.legal.life") }
        return kasse.trialOffered ? Lingo.f("kasse.legal.trial", price) : Lingo.f("kasse.legal.year", price)
    }

    private var outcomeText: String? {
        switch kasse.outcome {
        case .none, .bought: return nil
        case .pending: return Lingo.t("kasse.outcome.pending")
        case .failed: return Lingo.t("kasse.outcome.failed")
        case .nothingToRestore: return Lingo.t("kasse.outcome.nothing")
        }
    }
}
