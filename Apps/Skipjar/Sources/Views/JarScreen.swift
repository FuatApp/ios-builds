import JarCore
import SwiftUI

/// Startseite: das Glas der Runde, heute eintragen, Drang-Knopf, Karte teilen.
struct JarScreen: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    let openBuddy: () -> Void

    @State private var waveOpen = false
    @State private var cardOpen = false
    @State private var proOpen = false
    @State private var newRoundOpen = false
    @Environment(\.horizontalSizeClass) private var widthClass

    var body: some View {
        NavigationStack {
            BalancedScroll {
                VStack(spacing: 18) {
                    if let pledge = pantry.focus {
                        header(pledge)
                        JarPicture(kept: pledge.keptDays, slips: pledge.slips, capacity: pledge.length)
                            .frame(maxWidth: JarRoom.jar(widthClass))
                            .padding(.vertical, 6)
                        figures(pledge)
                        todayPanel(pledge)
                        catchUp(pledge)
                        urgeButton
                        Button {
                            cardOpen = true
                        } label: {
                            Label(LocalizedStringKey(pledge.phase(on: pantry.today) == .finished ? "jar.certificate" : "jar.share"),
                                  systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(JarButtonStyle(tone: .quiet))
                        .accessibilityIdentifier("jar.share")
                    } else {
                        emptyState
                    }
                }
                .padding(20)
                .frame(maxWidth: JarRoom.column(widthClass))
                .frame(maxWidth: .infinity)
            }
            .background(JarInk.aubergine.ignoresSafeArea())
            .foregroundStyle(JarInk.sugar)
            .navigationTitle(Text("tab.jar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(JarInk.aubergine, for: .navigationBar)
            .toolbar { roundMenu }
            .safeAreaInset(edge: .bottom, spacing: 0) { BillboardStrip(spot: .jar) }
            .sheet(isPresented: $waveOpen) { WaveExercise() }
            .sheet(isPresented: $cardOpen) { CardStudio() }
            .sheet(isPresented: $proOpen) { ProReceipt() }
            .sheet(isPresented: $newRoundOpen) { NewRoundSheet() }
        }
    }

    // MARK: Teile

    private func header(_ pledge: Pledge) -> some View {
        VStack(spacing: 6) {
            Text(RoundText.title(pledge)).font(JarInk.display(28)).multilineTextAlignment(.center)
            Text(RoundText.phase(pledge, today: pantry.today))
                .font(.subheadline)
                .foregroundStyle(JarInk.mint)
                .accessibilityIdentifier("jar.phase")
        }
    }

    private func figures(_ pledge: Pledge) -> some View {
        let tally = pantry.tally(for: pledge)
        return HStack(spacing: 10) {
            FigureTile(value: "\(pledge.keptDays)", caption: "jar.figure.kept")
            FigureTile(value: RoundText.avoided(pledge.vice, tally: tally), caption: LocalizedStringKey("jar.figure.avoided." + pledge.vice.rawValue))
            FigureTile(value: "\(pledge.jokersLeft)", caption: "jar.figure.jokers")
        }
    }

    @ViewBuilder
    private func todayPanel(_ pledge: Pledge) -> some View {
        switch pledge.phase(on: pantry.today) {
        case .upcoming(let gap):
            Slab {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Phrase.format("jar.upcoming", gap)).font(.headline)
                    Text("jar.upcoming.hint").font(.subheadline).opacity(0.8)
                }
            }
        case .running:
            if let done = pledge.outcome(on: pantry.today) {
                Slab {
                    HStack {
                        Image(systemName: done == .kept ? "checkmark.seal.fill" : "arrow.uturn.backward.circle")
                            .foregroundStyle(done == .kept ? JarInk.mint : JarInk.coral)
                            .font(.title2)
                        Text(LocalizedStringKey(done == .kept ? "jar.today.kept" : "jar.today.slipped")).font(.headline)
                        Spacer()
                        Button("jar.today.undo") { pantry.record(nil, on: pantry.today, in: pledge.id) }
                            .font(.subheadline)
                            .accessibilityIdentifier("jar.undo")
                    }
                }
            } else {
                VStack(spacing: 10) {
                    Text("jar.today.ask").font(.headline)
                    HStack(spacing: 10) {
                        Button {
                            pantry.record(.kept, on: pantry.today, in: pledge.id)
                        } label: {
                            Label("jar.kept", systemImage: "checkmark").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(JarButtonStyle(tone: .mint))
                        .accessibilityIdentifier("jar.kept")
                        Button {
                            pantry.record(.slipped, on: pantry.today, in: pledge.id)
                        } label: {
                            Text("jar.slipped").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(JarButtonStyle(tone: .quiet))
                        .accessibilityIdentifier("jar.slipped")
                    }
                    if pledge.jokersLeft == 0 && !pledge.isBroken {
                        Text("jar.jokers.none").font(.footnote).foregroundStyle(JarInk.coral)
                    }
                }
            }
        case .finished:
            Slab {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Phrase.format("jar.finished", pledge.keptDays, pledge.length)).font(.headline)
                    Text("jar.finished.hint").font(.subheadline).opacity(0.8)
                }
            }
        }
    }

    /// Bis zu drei vergessene Tage nachtragen.
    @ViewBuilder
    private func catchUp(_ pledge: Pledge) -> some View {
        let missing = Array(pledge.unrecorded(before: pantry.today).suffix(3))
        if !missing.isEmpty {
            Slab {
                VStack(alignment: .leading, spacing: 10) {
                    Text("jar.catchup").font(.subheadline.weight(.semibold))
                    ForEach(missing, id: \.self) { day in
                        HStack {
                            Text(DayText.short(day)).font(JarInk.figures(15))
                            Spacer()
                            Button("jar.kept.short") { pantry.record(.kept, on: day, in: pledge.id) }
                                .buttonStyle(.borderedProminent)
                            Button("jar.slipped.short") { pantry.record(.slipped, on: day, in: pledge.id) }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
    }

    private var urgeButton: some View {
        HStack(spacing: 10) {
            Button {
                waveOpen = true
            } label: {
                Label("jar.urge", systemImage: "water.waves").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(JarButtonStyle(tone: .coral))
            .accessibilityIdentifier("jar.urge")
            Button {
                openBuddy()
            } label: {
                Image(systemName: "bubble.left.fill").font(.headline).frame(width: 52, height: 52)
            }
            .buttonStyle(JarButtonStyle(tone: .quiet))
            .accessibilityLabel(Text("tab.buddy"))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            JarPicture(kept: 0, slips: 0, capacity: 31).frame(maxWidth: 200)
            Text("jar.empty").font(.headline)
            Button("jar.new") { newRoundOpen = true }
                .buttonStyle(JarButtonStyle(tone: .mint))
        }
    }

    @ToolbarContentBuilder
    private var roundMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                ForEach(pantry.ledger.pledges) { pledge in
                    Button(RoundText.title(pledge)) { pantry.focusOn(pledge.id) }
                }
                Divider()
                Button {
                    if GratisLimits.mayOpenRound(openRounds: pantry.openRounds.count, pro: till.ownsPro) {
                        newRoundOpen = true
                    } else {
                        proOpen = true
                    }
                } label: {
                    Label("jar.new", systemImage: "plus")
                }
            } label: {
                Image(systemName: "square.stack")
            }
            .accessibilityIdentifier("jar.rounds")
        }
    }
}

/// Kachel mit großer Zahl.
struct FigureTile: View {
    let value: String
    let caption: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(JarInk.display(22)).minimumScaleFactor(0.6).lineLimit(1)
            Text(caption).font(.caption).opacity(0.75).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(JarInk.plum, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Texte rund um eine Runde.
enum RoundText {
    static func title(_ pledge: Pledge) -> String {
        if let label = pledge.label, !label.isEmpty { return label }
        return Phrase.format("round.title", Phrase.lookup("vice.\(pledge.vice.rawValue).title"),
                             Phrase.lookup("stretch.\(pledge.stretch.rawValue).short"))
    }

    static func phase(_ pledge: Pledge, today: DayStamp) -> String {
        switch pledge.phase(on: today) {
        case .upcoming: return DayText.startsIn(pledge.start, today: today)
        case .running(let number): return Phrase.format("round.day.of", number, pledge.length)
        case .finished: return Phrase.lookup("round.over")
        }
    }

    /// Hauptzahl des Vermiedenen: Zucker in g/kg, Drinks, Stunden oder Geld.
    static func avoided(_ vice: Vice, tally: Tally) -> String {
        switch vice {
        case .sugar: return Phrase.mass(tally.sugarGrams)
        case .alcohol: return tally.drinks.formatted(.number.precision(.fractionLength(0)))
        case .scrolling: return tally.hours.formatted(.number.precision(.fractionLength(0))) + " h"
        case .custom: return Phrase.money(tally.money)
        }
    }
}
