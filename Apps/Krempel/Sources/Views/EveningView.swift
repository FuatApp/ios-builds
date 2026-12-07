import SwiftUI
import KrempelCore

/// Abend: Tagesbilanz, Miete-Fortschritt, Trödler mit Kuriositäten, eigene Kuriositäten (max. 5 Plätze).
struct EveningView: View {
    @EnvironmentObject private var session: GameSession
    @State private var discardCandidate: String?

    var body: some View {
        if let run = session.run {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("evening.title")
                        .font(Fleamark.pixel(28, relativeTo: .title))
                    summary(run)
                    rentProgress(run)
                    dealer(run)
                    owned(run)
                    Button {
                        session.endDay()
                    } label: {
                        if run.isDayFour {
                            Text(String(format: String(localized: "evening.payRent"), run.rentDue.grouped))
                        } else {
                            Text("evening.next")
                        }
                    }
                    .buttonStyle(run.isDayFour && run.cash < run.rentDue ? SignButtonStyle(fill: Fleamark.woodDark) : SignButtonStyle())
                    .accessibilityIdentifier("evening.next")
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("evening.root")
            .confirmationDialog(Text("evening.discard.title"),
                                isPresented: Binding(get: { discardCandidate != nil },
                                                     set: { if !$0 { discardCandidate = nil } }),
                                titleVisibility: .visible) {
                Button("evening.discard.confirm", role: .destructive) {
                    if let id = discardCandidate { session.discardCurio(id) }
                    discardCandidate = nil
                }
                Button("common.cancel", role: .cancel) { discardCandidate = nil }
            }
        }
    }

    private func summary(_ run: RunState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            line("evening.revenue", run.today.revenue.grouped)
            line("evening.sold", "\(run.today.sold)")
            line("evening.walked", "\(run.today.walked)")
            line("evening.missed", "\(run.today.missed)")
            line("evening.spent", run.today.spent.grouped)
        }
        .plank()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("evening.summary")
    }

    private func line(_ key: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(key).font(.body)
            Spacer()
            Text(value)
                .font(Fleamark.pixel(20, relativeTo: .body))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func rentProgress(_ run: RunState) -> some View {
        let rent = max(run.rentDue, 1)
        let fraction = min(Double(run.cash) / Double(rent), 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text(String(format: String(localized: "evening.rent"), run.act, run.rentDue.grouped, run.daysLeftInAct))
                .font(.headline)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Fleamark.paperDeep)
                    Rectangle().fill(fraction >= 1 ? Fleamark.moss : Fleamark.coin)
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 18)
            .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 2))
            .accessibilityHidden(true)
            HStack {
                CoinLabel(amount: run.cash, size: 20)
                Text(verbatim: "/ \(run.rentDue.grouped)")
                    .font(Fleamark.pixel(20, relativeTo: .body))
            }
        }
        .plank(Fleamark.awningCream)
    }

    private func dealer(_ run: RunState) -> some View {
        let slots = session.catalog.balance.curioSlots
        return VStack(alignment: .leading, spacing: 10) {
            Text("evening.dealer")
                .font(Fleamark.pixel(22, relativeTo: .title3))
            Text(String(format: String(localized: "evening.slots"), run.curios.count, slots))
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
            if run.curioShop.isEmpty {
                Text("evening.dealer.empty")
                    .font(.body)
            }
            ForEach(Array(run.curioShop.enumerated()), id: \.offset) { index, id in
                let price = session.curioPrice(id)
                let owned = run.curios.contains(id)
                let possible = !owned && run.cash >= price && run.curios.count < slots
                curioRow(id) {
                    Button {
                        session.buyCurio(id)
                    } label: {
                        HStack(spacing: 4) {
                            Text(LocalizedStringKey(owned ? "evening.owned" : "evening.buy"))
                            if !owned { Text(price.grouped).monospacedDigit() }
                        }
                    }
                    .buttonStyle(SignButtonStyle(fill: possible ? Fleamark.moss : Fleamark.paperDeep,
                                                 text: possible ? .white : Fleamark.inkSoft))
                    .frame(maxWidth: 160)
                    .disabled(!possible)
                    .accessibilityIdentifier("evening.curio.\(index)")
                }
            }
        }
        .plank()
    }

    @ViewBuilder
    private func owned(_ run: RunState) -> some View {
        if !run.curios.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("evening.mine")
                    .font(.headline)
                ForEach(run.curios, id: \.self) { id in
                    curioRow(id) {
                        Button {
                            discardCandidate = id
                        } label: {
                            Image(systemName: "trash")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(Text("evening.discard.title"))
                    }
                }
            }
            .plank(Fleamark.paperDeep)
        }
    }

    private func curioRow<Accessory: View>(_ id: String, @ViewBuilder accessory: () -> Accessory) -> some View {
        let def = session.curioDef(id)
        return HStack(alignment: .top, spacing: 10) {
            PixelArt(ArtName.curio(id), size: 44, tint: Fleamark.awning, letter: def?.name(session.lang) ?? "?")
            VStack(alignment: .leading, spacing: 2) {
                Text(def?.name(session.lang) ?? id)
                    .font(.headline)
                Text(def?.desc(session.lang) ?? "")
                    .font(.subheadline)
                    .foregroundStyle(Fleamark.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            accessory()
        }
    }
}
