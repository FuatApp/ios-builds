import JarCore
import SwiftUI

/// Tageskarte bzw. Urkunde im Story-Format (1080 × 1920), lokal gerendert und mit Stand-Code geteilt.
struct CardStudio: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(Billboard.self) private var billboard
    @Environment(\.dismiss) private var dismiss

    @State private var look = CardLook.night
    @State private var shared = false
    @State private var proOpen = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let pledge = pantry.focus {
                    let card = DayCard(facts: PostcardFacts.make(pledge, pantry: pantry), look: look)
                    card
                        .frame(width: 270, height: 480)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                        .accessibilityIdentifier("card.preview")
                    if PostcardFacts.isCertificate(pledge, today: pantry.today) {
                        Picker("card.look", selection: $look) {
                            ForEach(CardLook.allCases, id: \.self) { option in
                                Text(LocalizedStringKey("card.look." + option.rawValue)).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: look) { _, chosen in
                            if chosen != .night && !till.ownsPro {
                                look = .night
                                proOpen = true
                            }
                        }
                    }
                    if let picture = CardStudio.render(card) {
                        let stand = pantry.myStanding(for: pledge)
                        ShareLink(item: picture,
                                  subject: Text("card.subject"),
                                  message: Text(Phrase.format("card.message", RoundCode.link(for: stand).absoluteString, RoundCode.text(for: stand))),
                                  preview: SharePreview(Text("card.subject"), image: picture)) {
                            Label("card.share", systemImage: "square.and.arrow.up").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(JarButtonStyle(tone: .mint))
                        .simultaneousGesture(TapGesture().onEnded { shared = true })
                        .accessibilityIdentifier("card.share")
                    }
                    Text("card.note").font(.footnote).opacity(0.7).multilineTextAlignment(.center)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(JarInk.aubergine.ignoresSafeArea())
            .foregroundStyle(JarInk.sugar)
            .navigationTitle(Text("card.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("act.close") { dismiss() }.accessibilityIdentifier("card.close") }
            }
            .sheet(isPresented: $proOpen) { ProReceipt() }
            .onDisappear {
                // Vollbild höchstens danach, nie während des Teilens.
                if shared { billboard.cardShared() }
            }
        }
    }

    /// 1080 × 1920 Pixel.
    @MainActor
    static func render(_ card: DayCard) -> Image? {
        let renderer = ImageRenderer(content: card.frame(width: 360, height: 640).environment(\.colorScheme, .dark))
        renderer.scale = 3
        guard let picture = renderer.uiImage else { return nil }
        return Image(uiImage: picture)
    }
}

/// Farbstellung der Urkunde (Pro: alle drei, Gratis: Nacht).
enum CardLook: String, CaseIterable {
    case night
    case mint
    case paper
}

/// Was auf der Karte steht, unabhängig von der Darstellung.
struct PostcardFacts: Equatable {
    var nickname: String
    var title: String
    var dayNumber: Int
    var length: Int
    var kept: Int
    var vice: Vice
    var tally: Tally
    var code: String
    var certificate: Bool
    var span: String

    static func isCertificate(_ pledge: Pledge, today: DayStamp) -> Bool {
        pledge.phase(on: today) == .finished
    }

    @MainActor
    static func make(_ pledge: Pledge, pantry: Pantry) -> PostcardFacts {
        let stand = pantry.myStanding(for: pledge)
        return PostcardFacts(nickname: stand.nickname, title: RoundText.title(pledge), dayNumber: max(stand.dayNumber, 0),
                         length: pledge.length, kept: pledge.keptDays, vice: pledge.vice, tally: pantry.tally(for: pledge),
                         code: RoundCode.text(for: stand), certificate: isCertificate(pledge, today: pantry.today),
                         span: DayText.span(pledge.start, length: pledge.length))
    }
}

/// Die Karte selbst (360 × 640 Punkte, gerendert mit Faktor 3).
struct DayCard: View {
    let facts: PostcardFacts
    let look: CardLook

    var body: some View {
        ZStack {
            background
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: "SKIPJAR")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .tracking(4)
                    .opacity(0.8)
                if facts.certificate {
                    Text("card.certificate.head").font(JarInk.display(34))
                    Text(Phrase.format("card.certificate.line", facts.nickname, facts.kept, facts.length)).font(.system(size: 17, design: .serif))
                } else {
                    Text(Phrase.format("card.day", facts.dayNumber)).font(JarInk.display(54))
                    Text(Phrase.format("card.of", facts.length, facts.title)).font(.system(size: 17, design: .serif)).opacity(0.85)
                }
                JarPicture(kept: facts.kept, slips: 0, capacity: facts.length, glass: ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 230)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(PostcardFacts.lines(facts), id: \.self) { line in
                        Text(line).font(.system(size: 18, weight: .semibold, design: .serif)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Text("card.estimate").font(.system(size: 11)).opacity(0.7)
                }
                Spacer(minLength: 0)
                Text(facts.code).font(.system(size: 11, weight: .medium, design: .monospaced)).opacity(0.75)
                Text(facts.span).font(.system(size: 11)).opacity(0.6)
            }
            .padding(28)
            .foregroundStyle(ink)
        }
    }

    private var ink: Color { look == .paper ? JarInk.aubergine : (look == .mint ? JarInk.aubergine : JarInk.sugar) }

    @ViewBuilder
    private var background: some View {
        switch look {
        case .night:
            JarInk.aubergine
        case .mint:
            JarInk.mint
        case .paper:
            JarInk.sugar
        }
    }
}

extension PostcardFacts {
    /// Zwei Zeilen: Vermiedenes und Ersparnis, nur wenn sie etwas sagen.
    static func lines(_ facts: PostcardFacts) -> [String] {
        var out: [String] = []
        switch facts.vice {
        case .sugar where facts.tally.sugarGrams > 0:
            out.append(Phrase.format("card.line.sugar", Phrase.mass(facts.tally.sugarGrams)))
        case .alcohol where facts.tally.drinks > 0:
            out.append(Phrase.format("card.line.drinks", Int(facts.tally.drinks.rounded())))
        case .scrolling where facts.tally.hours > 0:
            out.append(Phrase.format("card.line.hours", Int(facts.tally.hours.rounded())))
        default:
            break
        }
        if facts.tally.money >= 1 {
            out.append(Phrase.format("card.line.money", Phrase.money(facts.tally.money)))
        }
        if out.isEmpty { out.append(Phrase.format("card.line.kept", facts.kept)) }
        return out
    }
}
